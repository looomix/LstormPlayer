using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Platform.Storage;
using Avalonia.Threading;
using LstormPlayer.Setup.Controls;
using Microsoft.Win32;
using static LstormPlayer.Setup.InstallerL10n;

namespace LstormPlayer.Setup;

public partial class MainWindow : Window
{
    private enum Phase { Ready, Installing, Done, Error, Uninstalling, UninstallDone }

    private static IReadOnlyList<string> InstallSteps => new[] { T("准备"), T("复制文件"), T("写入集成"), T("完成") };
    private static IReadOnlyList<string> UninstallSteps => new[] { T("准备"), T("移除文件"), T("清理登记"), T("完成") };

    private static readonly IBrush MutedBrush = new SolidColorBrush(Color.Parse("#8FA3C0"));
    private static readonly IBrush ErrorBrush = new SolidColorBrush(Color.Parse("#FF8A93"));

    private readonly InstallerEngine _engine = new();
    private readonly bool _uninstallMode;
    private readonly DispatcherTimer _smoothing;

    private CancellationTokenSource? _cts;
    private Phase _phase = Phase.Ready;
    private string _installDir = string.Empty;
    private string _uninstallDir = string.Empty;
    private string? _pendingCleanupDir;
    private double _target;
    private double _displayed;
    private PayloadStats? _stats;
    private bool _cancelRequested;
    private bool _suppressLanguageChange;

    public MainWindow() : this(false)
    {
    }

    public MainWindow(bool uninstallMode)
    {
        _uninstallMode = uninstallMode;
        InitializeComponent();
        Title = _uninstallMode ? T("LstormPlayer 卸载程序") : T("LstormPlayer 安装程序");
        TitleBarText.Text = _uninstallMode ? "LstormPlayer Uninstall" : "LstormPlayer Setup";
        ToolTip.SetTip(MinimizeButton, T("最小化"));
        ToolTip.SetTip(CloseButton, T("关闭"));

        try
        {
            // 安装版与独立卸载版的程序集名不同（LstormPlayer-Setup / LstormPlayer-Uninstall），按实际程序集名定位资源
            string asmName = typeof(MainWindow).Assembly.GetName().Name ?? "LstormPlayer-Setup";
            using (var ico = AssetLoader.Open(new Uri($"avares://{asmName}/Assets/app.ico")))
                Icon = new WindowIcon(ico);
            using (var png = AssetLoader.Open(new Uri($"avares://{asmName}/Assets/app.png")))
                LogoImage.Source = new Bitmap(png);
        }
        catch
        {
            // 图标资源缺失不影响安装流程
        }

        VersionChip.Text = $"v{InstallerEngine.AppVersion} · Windows x64";

        _smoothing = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(33) };
        _smoothing.Tick += (_, _) => OnSmoothTick();
        _smoothing.Start();

        KeyDown += OnWindowKeyDown;
        Closing += OnWindowClosing;
        Closed += (_, _) =>
        {
            _smoothing.Stop();
            try { _cts?.Cancel(); } catch { /* 忽略 */ }
            _cts?.Dispose();
            _cts = null;
        };

        if (_uninstallMode)
        {
            LanguageView.IsVisible = false;
            MainContent.IsVisible = true;
            InitUninstallMode();
        }
        else
        {
            InitLanguageChooser();
        }
    }

    private void InitLanguageChooser()
    {
        LanguageView.IsVisible = true;
        MainContent.IsVisible = false;
        LanguageCombo.Items.Clear();
        var langs = InstallerL10n.Languages;
        string preferred = DetectDefaultLanguage();
        int selected = 0;
        _suppressLanguageChange = true;
        for (int i = 0; i < langs.Count; i++)
        {
            if (langs[i].Code == preferred)
                selected = i;
            LanguageCombo.Items.Add(new ComboBoxItem { Content = langs[i].NativeName, Tag = langs[i].Code });
        }
        LanguageCombo.SelectedIndex = selected;
        _suppressLanguageChange = false;
        ApplyLanguageChooserText(langs[selected]);
    }

    private void ApplyLanguageChooserText(InstallerLanguage lang)
    {
        SetLanguage(lang.Code);
        FlowDirection = lang.IsRtl ? FlowDirection.RightToLeft : FlowDirection.LeftToRight;
        Title = T("LstormPlayer 安装程序");
        LanguageHeadline.Text = T("选择语言");
        LanguageSubText.Text = T("请选择安装程序使用的语言");
        LanguageContinueButton.Content = T("下一步");
        LanguageFootNote.Text = T("仅写入当前用户 · 无需管理员权限 · 完全离线");
        ToolTip.SetTip(MinimizeButton, T("最小化"));
        ToolTip.SetTip(CloseButton, T("关闭"));
    }

    private void LanguageCombo_SelectionChanged(object? sender, SelectionChangedEventArgs e)
    {
        if (_suppressLanguageChange)
            return;
        if (LanguageCombo.SelectedItem is ComboBoxItem item && item.Tag is string code)
        {
            var lang = InstallerL10n.Languages.FirstOrDefault(l => l.Code == code) ?? InstallerL10n.Languages[0];
            ApplyLanguageChooserText(lang);
        }
    }

    private void LanguageContinue_Click(object? sender, RoutedEventArgs e) => ContinueFromLanguageChooser();

    private void ContinueFromLanguageChooser()
    {
        if (!LanguageView.IsVisible)
            return;
        if (LanguageCombo.SelectedItem is ComboBoxItem item && item.Tag is string code)
            SetLanguage(code);
        var lang = CurrentLanguage;
        FlowDirection = lang.IsRtl ? FlowDirection.RightToLeft : FlowDirection.LeftToRight;
        LanguageView.IsVisible = false;
        MainContent.IsVisible = true;
        InitInstallMode();
    }

    private void ApplyInstallTexts()
    {
        Title = T("LstormPlayer 安装程序");
        HeadlineText.Text = T("安装 LstormPlayer");
        SubText.Text = T("纯粹 · 本地 · 全格式。开源离线影音播放器，支持全格式解码与硬件加速。");
        DestinationLabel.Text = T("安装位置");
        ChangeDirButton.Content = T("更改…");
        ToolTip.SetTip(ChangeDirButton, T("选择安装位置：将在所选文件夹下自动创建 LstormPlayer 文件夹（选择已有的 LstormPlayer 文件夹则直接使用）"));
        DesktopShortcutBox.Content = T("创建桌面快捷方式");
        LaunchAfterBox.Content = T("安装完成后启动 LstormPlayer");
        RemoveDataBox.Content = T("同时删除设置、播放记录与本地缓存");
        OpenFolderButton.Content = T("打开安装目录");
        DefaultAppsButton.Content = T("设为默认播放器");
        FootNote.Text = T("仅写入当前用户 · 无需管理员权限 · 完全离线");
        ToolTip.SetTip(MinimizeButton, T("最小化"));
        ToolTip.SetTip(CloseButton, T("关闭"));
    }

    private void InitInstallMode()
    {
        ApplyInstallTexts();
        _installDir = InstallerEngine.ResolveInitialInstallDir();
        DestText.Text = _installDir;
        ProgressLine.Labels = InstallSteps;
        StageText.Text = T("准备安装");
        DestHint.Text = T("正在读取安装包信息…");
        ApplyReadyUi();
        _ = LoadStatsAsync();
    }

    private void InitUninstallMode()
    {
        _uninstallDir = ResolveUninstallDir();
        HeadlineText.Text = T("卸载 LstormPlayer");
        SubText.Text = T("将移除 LstormPlayer 的程序文件、快捷方式与卸载登记，默认保留你的设置、播放记录与缓存。");
        DestinationLabel.Text = T("卸载位置");
        DestText.Text = _uninstallDir;
        ChangeDirButton.IsVisible = false;
        DesktopShortcutBox.IsVisible = false;
        LaunchAfterBox.IsVisible = false;
        RemoveDataBox.IsVisible = true;
        ProgressLine.Labels = UninstallSteps;
        StageText.Text = T("准备卸载");
        FootNote.Text = T("仅移除当前用户的安装 · 无需管理员权限 · 完全离线");

        bool exists = SafeFileExists(Path.Combine(_uninstallDir, InstallerEngine.AppExeName));
        DestHint.Text = exists
            ? T("程序目录、开始菜单与桌面快捷方式将被移除")
            : T("未找到已安装的 LstormPlayer，可能已被移除。");
        ApplyReadyUi();
    }

    private static string ResolveUninstallDir()
    {
        try
        {
            string? exeDir = Path.GetDirectoryName(Environment.ProcessPath ?? string.Empty);
            if (!string.IsNullOrEmpty(exeDir) && SafeFileExists(Path.Combine(exeDir, InstallerEngine.AppExeName)))
                return exeDir;
        }
        catch
        {
            // 忽略
        }

        var def = InstallerEngine.DefaultInstallDir;
        if (SafeFileExists(Path.Combine(def, InstallerEngine.AppExeName)))
            return def;

        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(InstallerEngine.UninstallRegSubKey);
            if (key?.GetValue("InstallLocation") is string loc && !string.IsNullOrWhiteSpace(loc) &&
                SafeFileExists(Path.Combine(loc, InstallerEngine.AppExeName)))
                return loc;
        }
        catch
        {
            // 忽略
        }

        return def;
    }

    private static bool SafeFileExists(string path)
    {
        try { return File.Exists(path); } catch { return false; }
    }

    private async Task LoadStatsAsync()
    {
        try
        {
            _stats = await Task.Run(InstallerEngine.GetPayloadStats);
        }
        catch
        {
            _stats = null;
        }
        if (_phase == Phase.Ready)
            UpdateDestHint();
    }

    private void UpdateDestHint()
    {
        if (_uninstallMode)
            return;

        bool existing = SafeFileExists(Path.Combine(_installDir, InstallerEngine.AppExeName));
        string space = _stats is { InstalledBytes: > 0 } s
            ? F("约 {0} MB", Math.Max(1, s.InstalledBytes / 1048576.0).ToString("0"))
            : T("约 150 MB");
        DestHint.Text = existing
            ? F("检测到已有 LstormPlayer，将覆盖升级到 v{0} · 需要{1} 空间", InstallerEngine.AppVersion, space)
            : F("需要{0} 空间 · 无需管理员权限 · 完全离线安装", space);
    }

    // ── 动画与进度 ──

    private void OnSmoothTick()
    {
        if (Math.Abs(_target - _displayed) < 0.0003)
            return;

        double delta = _target - _displayed;
        double factor = delta > 0.18 ? 0.34 : (delta < 0 ? 0.35 : 0.17);
        _displayed += delta * factor;
        if (Math.Abs(_target - _displayed) < 0.0004)
            _displayed = _target;
        _displayed = Math.Clamp(_displayed, 0, 1);

        ProgressLine.Progress = _displayed;
        UpdatePercentText();
    }

    private void UpdatePercentText()
    {
        int pct = (int)Math.Floor(_displayed * 100.0 + 0.00001);
        PercentText.Text = Math.Clamp(pct, 0, 100).ToString();
    }

    private void ResetProgress()
    {
        _target = 0;
        _displayed = 0;
        PercentText.Text = "0";
        ProgressLine.Progress = 0;
        ProgressLine.StepIndex = 0;
        ProgressLine.State = StormProgressState.Idle;
    }

    private void OnInstallProgress(InstallProgress p)
    {
        if (_phase != Phase.Installing)
            return;

        _target = p.Fraction;
        ProgressLine.StepIndex = p.StepIndex;
        StageText.Text = p.Stage;
        DetailText.Text = p.Detail;
        if (p.BytesTotal > 0)
        {
            string bytes = $"{p.BytesDone / 1048576.0:0.0} / {p.BytesTotal / 1048576.0:0.0} MB";
            if (p.BytesPerSecond > 64 * 1024)
                bytes += $"  ·  {p.BytesPerSecond / 1048576.0:0.0} MB/s";
            BytesText.Text = bytes;
        }
        else
        {
            BytesText.Text = string.Empty;
        }
    }

    private void OnUninstallProgress(UninstallProgress p)
    {
        if (_phase != Phase.Uninstalling)
            return;

        _target = p.Fraction;
        ProgressLine.StepIndex = p.StepIndex;
        StageText.Text = p.Stage;
        DetailText.Text = p.Detail;
        BytesText.Text = string.Empty;
    }

    // ── 交互事件 ──

    private async void Primary_Click(object? sender, RoutedEventArgs e)
    {
        if (_phase is Phase.Installing or Phase.Uninstalling)
            return;

        if (_phase == Phase.Done)
        {
            if (TryLaunchApp())
                Close();
            return;
        }

        if (_phase == Phase.UninstallDone)
        {
            Close();
            return;
        }

        if (_uninstallMode)
            await RunUninstallAsync();
        else
            await RunInstallAsync();
    }

    private void Secondary_Click(object? sender, RoutedEventArgs e)
    {
        if (_phase is Phase.Installing or Phase.Uninstalling)
        {
            RequestCancel();
            return;
        }
        Close();
    }

    private void RequestCancel()
    {
        if (_cancelRequested)
            return;
        if (_phase is not (Phase.Installing or Phase.Uninstalling))
            return;

        _cancelRequested = true;
        try { _cts?.Cancel(); } catch (ObjectDisposedException) { /* 已结束 */ }
        SecondaryButton.IsEnabled = false;
        DetailText.Foreground = MutedBrush;
        DetailText.Text = T("正在取消…");
    }

    private void Close_Click(object? sender, RoutedEventArgs e) => Close();

    private void Minimize_Click(object? sender, RoutedEventArgs e) => WindowState = WindowState.Minimized;

    private void TitleBar_PointerPressed(object? sender, PointerPressedEventArgs e)
    {
        if (e.GetCurrentPoint(this).Properties.IsLeftButtonPressed)
            BeginMoveDrag(e);
    }

    private async void ChangeDir_Click(object? sender, RoutedEventArgs e)
    {
        if (_uninstallMode || _phase is Phase.Installing or Phase.Uninstalling or Phase.Done or Phase.UninstallDone)
            return;

        try
        {
            IStorageFolder? start = null;
            try
            {
                var parent = Path.GetDirectoryName(_installDir);
                if (!string.IsNullOrEmpty(parent) && Directory.Exists(parent))
                    start = await StorageProvider.TryGetFolderFromPathAsync(parent);
            }
            catch
            {
                // 起始目录不可用时不指定
            }

            var options = new FolderPickerOpenOptions
            {
                Title = T("选择安装位置所在文件夹（将在其中自动创建 LstormPlayer 文件夹）"),
                AllowMultiple = false,
                SuggestedStartLocation = start
            };
            var folders = await StorageProvider.OpenFolderPickerAsync(options);
            if (folders.Count == 0)
                return;
            string? path = folders[0].TryGetLocalPath();
            if (string.IsNullOrWhiteSpace(path))
                return;

            // 选择任意文件夹即可：若本身不是 LstormPlayer 文件夹，则自动在其下创建 LstormPlayer 子文件夹
            string resolved = InstallerEngine.ResolveInstallDirFromSelection(path);
            InstallerEngine.ValidateInstallDirectory(resolved, out _);
            _installDir = resolved;
            DestText.Text = _installDir;
            UpdateDestHint();
            ClearDetail();
        }
        catch (Exception ex)
        {
            ShowErrorOnDetail(ex.Message);
        }
    }

    private void OpenFolder_Click(object? sender, RoutedEventArgs e)
    {
        try
        {
            if (Directory.Exists(_installDir))
            {
                Process.Start(new ProcessStartInfo { FileName = _installDir, UseShellExecute = true });
            }
            else
            {
                ShowErrorOnDetail(T("安装目录不存在。"));
            }
        }
        catch (Exception ex)
        {
            ShowErrorOnDetail(F("无法打开安装目录：{0}", ex.Message));
        }
    }

    private void OpenDefaultApps_Click(object? sender, RoutedEventArgs e)
    {
        try
        {
            Process.Start(new ProcessStartInfo
            {
                FileName = "ms-settings:defaultapps?registeredAppUser=LstormPlayer",
                UseShellExecute = true
            });
        }
        catch (Exception ex)
        {
            ShowErrorOnDetail(F("无法打开 Windows 默认应用设置：{0}", ex.Message));
        }
    }

    private void OnWindowKeyDown(object? sender, KeyEventArgs e)
    {
        if (LanguageView.IsVisible && e.Key == Key.Enter)
        {
            ContinueFromLanguageChooser();
            e.Handled = true;
            return;
        }
        if (e.Key == Key.Escape)
        {
            if (_phase is Phase.Installing or Phase.Uninstalling)
                RequestCancel();
            else
                Close();
            e.Handled = true;
        }
    }

    private void OnWindowClosing(object? sender, WindowClosingEventArgs e)
    {
        if (_phase is Phase.Installing or Phase.Uninstalling)
        {
            e.Cancel = true;
            DetailText.Foreground = MutedBrush;
            DetailText.Text = T("正在处理，请等待完成或先点击「取消」。");
            return;
        }

        if (_pendingCleanupDir != null)
        {
            string dir = _pendingCleanupDir;
            _pendingCleanupDir = null;
            ShortcutHelper.ScheduleDirectoryCleanup(dir);
        }
    }

    // ── 安装流程 ──

    private async Task RunInstallAsync()
    {
        _phase = Phase.Installing;
        _cancelRequested = false;
        _target = 0;
        _displayed = 0;
        PercentText.Text = "0";
        ProgressLine.Progress = 0;
        ProgressLine.StepIndex = 0;
        ProgressLine.State = StormProgressState.Working;
        StageText.Text = T("准备安装");
        BytesText.Text = string.Empty;
        DetailText.Foreground = MutedBrush;
        DetailText.Text = T("正在准备…");
        ToolTip.SetTip(DetailText, null);
        _cts = new CancellationTokenSource();
        ApplyBusyUi();

        try
        {
            var progress = new CallbackProgress<InstallProgress>(OnInstallProgress);
            bool desktopShortcut = DesktopShortcutBox.IsChecked == true;
            bool launchAfter = LaunchAfterBox.IsChecked == true;
            await Task.Run(() => _engine.InstallAsync(_installDir, desktopShortcut, progress, _cts.Token));

            _phase = Phase.Done;
            _target = 1;
            ProgressLine.StepIndex = 3;
            ProgressLine.State = StormProgressState.Success;
            StageText.Text = T("全部完成");
            DetailText.Text = string.Empty;
            var s = _stats;
            BytesText.Text = s is { FileCount: > 0 }
                ? F("{0} 个文件 · {1} MB 已就绪", s.FileCount, (s.InstalledBytes / 1048576.0).ToString("0.0"))
                : T("已就绪");

            for (int i = 0; i < 30 && _displayed < 0.999; i++)
                await Task.Delay(20);
            _displayed = 1;
            ProgressLine.Progress = 1;
            PercentText.Text = "100";
            ApplyDoneUi();
            if (launchAfter && TryLaunchApp())
                Close();
        }
        catch (OperationCanceledException)
        {
            ResetProgress();
            _phase = Phase.Ready;
            ApplyReadyUi();
            StageText.Text = T("准备安装");
            BytesText.Text = string.Empty;
            DetailText.Foreground = MutedBrush;
            DetailText.Text = T("已取消安装，没有留下半成品文件。");
        }
        catch (Exception ex)
        {
            _phase = Phase.Error;
            ProgressLine.State = StormProgressState.Error;
            StageText.Text = T("安装失败");
            BytesText.Text = string.Empty;
            DetailText.Foreground = ErrorBrush;
            DetailText.Text = ex.Message;
            ToolTip.SetTip(DetailText, ex.Message);
            UpdateDestHint();
            ApplyErrorUi(T("重试安装"));
        }
        finally
        {
            _cts?.Dispose();
            _cts = null;
            _cancelRequested = false;
        }
    }

    private bool TryLaunchApp()
    {
        try
        {
            string exe = Path.Combine(_installDir, InstallerEngine.AppExeName);
            if (!File.Exists(exe))
            {
                ShowErrorOnDetail(F("未找到 {0}，请重新安装。", InstallerEngine.AppExeName));
                return false;
            }
            Process.Start(new ProcessStartInfo
            {
                FileName = exe,
                WorkingDirectory = _installDir,
                UseShellExecute = true
            });
            return true;
        }
        catch (Exception ex)
        {
            ShowErrorOnDetail(F("启动 LstormPlayer 失败：{0}", ex.Message));
            return false;
        }
    }

    // ── 卸载流程 ──

    private async Task RunUninstallAsync()
    {
        _phase = Phase.Uninstalling;
        _cancelRequested = false;
        _target = 0;
        _displayed = 0;
        PercentText.Text = "0";
        ProgressLine.Progress = 0;
        ProgressLine.StepIndex = 0;
        ProgressLine.State = StormProgressState.Working;
        ProgressLine.Labels = UninstallSteps;
        StageText.Text = T("准备卸载");
        BytesText.Text = string.Empty;
        DetailText.Foreground = MutedBrush;
        DetailText.Text = T("正在检查安装目录…");
        ToolTip.SetTip(DetailText, null);
        _cts = new CancellationTokenSource();
        ApplyBusyUi();

        try
        {
            var progress = new CallbackProgress<UninstallProgress>(OnUninstallProgress);
            bool removeData = RemoveDataBox.IsChecked == true;
            await Task.Run(() => _engine.UninstallAsync(_uninstallDir, removeData, progress, _cts.Token));

            _phase = Phase.UninstallDone;
            _target = 1;
            ProgressLine.StepIndex = 3;
            ProgressLine.State = StormProgressState.Success;
            StageText.Text = T("全部完成");
            DetailText.Text = string.Empty;
            BytesText.Text = string.Empty;
            for (int i = 0; i < 30 && _displayed < 0.999; i++)
                await Task.Delay(20);
            _displayed = 1;
            ProgressLine.Progress = 1;
            PercentText.Text = "100";
            _pendingCleanupDir = _uninstallDir;
            ApplyUninstallDoneUi(removeData);
        }
        catch (OperationCanceledException)
        {
            ResetProgress();
            _phase = Phase.Ready;
            ApplyReadyUi();
            StageText.Text = T("准备卸载");
            DetailText.Foreground = MutedBrush;
            if (!SafeFileExists(Path.Combine(_uninstallDir, InstallerEngine.AppExeName)))
            {
                _pendingCleanupDir = _uninstallDir;
                PrimaryButton.IsEnabled = false;
                DestHint.Text = T("部分程序文件已移除；关闭窗口后将清理剩余安装目录。");
                DetailText.Text = T("已取消卸载（部分文件已移除）。");
            }
            else
            {
                DetailText.Text = T("已取消卸载。");
            }
        }
        catch (Exception ex)
        {
            _phase = Phase.Error;
            ProgressLine.State = StormProgressState.Error;
            StageText.Text = T("卸载未完成");
            DetailText.Foreground = ErrorBrush;
            DetailText.Text = ex.Message;
            ToolTip.SetTip(DetailText, ex.Message);
            bool exeRemoved = !SafeFileExists(Path.Combine(_uninstallDir, InstallerEngine.AppExeName));
            if (exeRemoved)
            {
                _pendingCleanupDir = _uninstallDir;
                DestHint.Text = T("程序文件已大部分移除，关闭窗口后将清理剩余安装目录。");
            }
            else
            {
                DestHint.Text = T("部分项目未能移除，请先关闭 LstormPlayer 后重试。");
            }
            ApplyErrorUi(T("重试卸载"));
            if (exeRemoved)
                PrimaryButton.IsVisible = false;
        }
        finally
        {
            _cts?.Dispose();
            _cts = null;
            _cancelRequested = false;
        }
    }

    // ── 界面状态 ──

    private void ApplyReadyUi()
    {
        PrimaryButton.IsVisible = true;
        SecondaryButton.Content = T("取消");
        SecondaryButton.IsEnabled = true;
        ChangeDirButton.IsEnabled = !_uninstallMode;
        DesktopShortcutBox.IsEnabled = true;
        LaunchAfterBox.IsEnabled = true;
        RemoveDataBox.IsEnabled = true;
        OptionsPanel.IsVisible = true;
        OpenFolderButton.IsVisible = false;
        DefaultAppsButton.IsVisible = false;
        FootNote.IsVisible = true;
        ToolTip.SetTip(DetailText, null);
        if (_uninstallMode)
        {
            PrimaryButton.Content = T("卸载 LstormPlayer");
            PrimaryButton.IsEnabled = SafeFileExists(Path.Combine(_uninstallDir, InstallerEngine.AppExeName));
        }
        else
        {
            PrimaryButton.Content = T("立即安装");
            PrimaryButton.IsEnabled = true;
        }
    }

    private void ApplyBusyUi()
    {
        PrimaryButton.IsVisible = true;
        PrimaryButton.IsEnabled = false;
        PrimaryButton.Content = _uninstallMode ? T("正在卸载…") : T("正在安装…");
        SecondaryButton.Content = T("取消");
        SecondaryButton.IsEnabled = true;
        ChangeDirButton.IsEnabled = false;
        DesktopShortcutBox.IsEnabled = false;
        LaunchAfterBox.IsEnabled = false;
        RemoveDataBox.IsEnabled = false;
        OpenFolderButton.IsVisible = false;
        DefaultAppsButton.IsVisible = false;
        FootNote.IsVisible = true;
    }

    private void ApplyErrorUi(string primaryText)
    {
        PrimaryButton.IsVisible = true;
        PrimaryButton.IsEnabled = true;
        PrimaryButton.Content = primaryText;
        SecondaryButton.Content = T("关闭");
        SecondaryButton.IsEnabled = true;
        ChangeDirButton.IsEnabled = !_uninstallMode && _phase == Phase.Error;
        DesktopShortcutBox.IsEnabled = true;
        LaunchAfterBox.IsEnabled = true;
        RemoveDataBox.IsEnabled = true;
        OptionsPanel.IsVisible = true;
        OpenFolderButton.IsVisible = false;
        DefaultAppsButton.IsVisible = false;
        FootNote.IsVisible = true;
    }

    private void ApplyDoneUi()
    {
        HeadlineText.Text = T("安装完成");
        SubText.Text = T("LstormPlayer 已安装，并已登记 56 种音视频格式的默认打开方式；若系统保留了原有默认应用，可点击左下角「设为默认播放器」在系统设置中一键确认。");
        DestHint.Text = F("已安装 v{0} · 可在 Windows「设置 → 应用」中随时卸载", InstallerEngine.AppVersion);
        ChangeDirButton.IsEnabled = false;
        OptionsPanel.IsVisible = false;
        OpenFolderButton.IsVisible = true;
        DefaultAppsButton.IsVisible = true;
        FootNote.IsVisible = false;
        SecondaryButton.Content = T("完成");
        SecondaryButton.IsEnabled = true;
        PrimaryButton.IsVisible = true;
        PrimaryButton.Content = T("启动 LstormPlayer");
        PrimaryButton.IsEnabled = true;
        DetailText.Foreground = MutedBrush;
        DetailText.Text = string.Empty;
        ToolTip.SetTip(DetailText, null);
    }

    private void ApplyUninstallDoneUi(bool removedUserData)
    {
        HeadlineText.Text = T("卸载完成");
        SubText.Text = T("LstormPlayer 已从这台电脑移除。关闭此窗口后将自动清理安装目录。");
        DestHint.Text = removedUserData ? T("已一并删除设置、播放记录与本地缓存") : T("设置、播放记录与本地缓存已保留");
        ChangeDirButton.IsEnabled = false;
        OptionsPanel.IsVisible = false;
        OpenFolderButton.IsVisible = false;
        DefaultAppsButton.IsVisible = false;
        FootNote.IsVisible = false;
        SecondaryButton.Content = T("完成");
        SecondaryButton.IsEnabled = true;
        PrimaryButton.IsVisible = false;
        PrimaryButton.IsEnabled = false;
        DetailText.Foreground = MutedBrush;
        DetailText.Text = string.Empty;
        ToolTip.SetTip(DetailText, null);
    }

    private void ClearDetail()
    {
        DetailText.Foreground = MutedBrush;
        DetailText.Text = string.Empty;
        ToolTip.SetTip(DetailText, null);
    }

    private void ShowErrorOnDetail(string message)
    {
        DetailText.Foreground = ErrorBrush;
        DetailText.Text = message;
        ToolTip.SetTip(DetailText, message);
    }

    private sealed class CallbackProgress<T> : IProgress<T>
    {
        private readonly Action<T> _handler;

        public CallbackProgress(Action<T> handler) => _handler = handler;

        public void Report(T value)
        {
            if (Dispatcher.UIThread.CheckAccess())
                _handler(value);
            else
                Dispatcher.UIThread.Post(() => _handler(value));
        }
    }
}