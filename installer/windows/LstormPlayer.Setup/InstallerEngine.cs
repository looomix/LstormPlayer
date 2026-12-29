using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Win32;
using static LstormPlayer.Setup.InstallerL10n;

namespace LstormPlayer.Setup;

public sealed record InstallProgress(
    double Fraction,
    int StepIndex,
    string Stage,
    string Detail,
    long BytesDone,
    long BytesTotal,
    double BytesPerSecond);

public sealed record PayloadStats(double PackageBytes, double InstalledBytes, int FileCount, string Version);
public sealed record UninstallProgress(double Fraction, int StepIndex, string Stage, string Detail);

/// <summary>安装/卸载的真实执行引擎（与界面完全解耦，便于单元测试）。</summary>
public sealed class InstallerEngine
{
    public const string PayloadResourceName = "payload.zip";
    public const string UninstallerResourceName = "uninstaller.exe";
    public const string UninstallRegSubKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\LstormPlayer";
    private const string DisplayName = "LstormPlayer";
    private const string Publisher = "LstormPlayer Open Source Project";
    public const string AppExeName = "lstormplayer.exe";
    public const string UninstallExeName = "uninstall.exe";

    private const string CompanyFolderName = "LstormPlayer Open Source Project";

    // ── 文件关联（与 lib/core/media_formats.dart 的 kVideoExtensions / kAudioExtensions 保持一致） ──
    public const string ProgId = "LstormPlayer.Media";
    private const string AppRegRoot = @"Software\LstormPlayer";
    private const string CapabilitiesRelPath = @"Software\LstormPlayer\Capabilities";
    private const string AssociationBackupSubKey = @"Software\LstormPlayer\AssociationBackup";
    private const string RegisteredApplicationsKey = @"Software\RegisteredApplications";
    private const string ApplicationsRegSubKey = @"Software\Classes\Applications\lstormplayer.exe";

    private static readonly string[] VideoExtensions =
    {
        ".mp4", ".m4v", ".mkv", ".webm", ".avi", ".wmv", ".asf", ".flv", ".f4v", ".mov", ".qt",
        ".rm", ".rmvb", ".ts", ".m2ts", ".mts", ".tp", ".trp", ".mpg", ".mpeg", ".mpe", ".vob",
        ".dat", ".3gp", ".3g2", ".ogv", ".ogm", ".divx", ".hevc", ".265", ".vp9", ".pmp",
    };

    private static readonly string[] AudioExtensions =
    {
        ".mp3", ".flac", ".ape", ".aac", ".m4a", ".wav", ".wma", ".ogg", ".oga", ".opus",
        ".ac3", ".dts", ".mka", ".tta", ".tak", ".aiff", ".aif", ".amr", ".mid", ".midi",
        ".m4b", ".m4p", ".ra", ".au",
    };

    /// <summary>安装器登记为默认打开方式的全部音视频扩展名（含点号）。</summary>
    public static IReadOnlyList<string> AssociatedExtensions { get; } =
        VideoExtensions.Concat(AudioExtensions).ToArray();

    public static string DefaultInstallDir =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "LstormPlayer");

    /// <summary>
    /// 安装界面初始位置：若卸载登记记录了已安装目录（用户可能装到任意盘符/文件夹）且主程序仍在，则优先定位到该目录，
    /// 再次运行安装程序即可直接覆盖升级，而不是在默认目录重复安装一份。
    /// </summary>
    public static string ResolveInitialInstallDir()
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(UninstallRegSubKey);
            if (key?.GetValue("InstallLocation") is string loc && !string.IsNullOrWhiteSpace(loc))
            {
                string normalized = NormalizeDirectory(loc);
                if (File.Exists(Path.Combine(normalized, AppExeName)))
                    return normalized;
            }
        }
        catch
        {
            // 注册表不可读时回退默认目录
        }
        return DefaultInstallDir;
    }

    /// <summary>
    /// 卸载「同时删除数据」时需要清理的目录：
    /// Flutter path_provider_windows 的 ApplicationSupportPath = %APPDATA%&lt;Company&gt;\&lt;Product&gt;（settings、着色器缓存），
    /// ApplicationCachePath = %LOCALAPPDATA%&lt;Company&gt;\&lt;Product&gt;；同时兼容旧版/开发构建可能使用的 %APPDATA%\LstormPlayer。
    /// </summary>
    public static IReadOnlyList<string> UserDataDirs
    {
        get
        {
            string roaming = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
            string local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            var dirs = new List<string>();
            if (!string.IsNullOrEmpty(roaming))
            {
                dirs.Add(Path.Combine(roaming, CompanyFolderName, "LstormPlayer"));
                dirs.Add(Path.Combine(roaming, "LstormPlayer"));
            }
            if (!string.IsNullOrEmpty(local))
            {
                dirs.Add(Path.Combine(local, CompanyFolderName, "LstormPlayer"));
                dirs.Add(Path.Combine(local, "LstormPlayer"));
            }
            return dirs;
        }
    }

    public static long PackageSize
    {
        get
        {
            try
            {
                using var s = typeof(InstallerEngine).Assembly.GetManifestResourceStream(PayloadResourceName);
                return s?.Length ?? 0;
            }
            catch
            {
                return 0;
            }
        }
    }

    public static long UninstallerResourceSize
    {
        get
        {
            try
            {
                using var s = typeof(InstallerEngine).Assembly.GetManifestResourceStream(UninstallerResourceName);
                return s?.Length ?? 0;
            }
            catch
            {
                return 0;
            }
        }
    }

    public static PayloadStats GetPayloadStats()
    {
        try
        {
            long uninstallerBytes = UninstallerResourceSize;
            using var s = typeof(InstallerEngine).Assembly.GetManifestResourceStream(PayloadResourceName);
            if (s == null)
                return new PayloadStats(0, 0, 0, string.Empty);
            long pkg = s.Length;
            using var zip = new ZipArchive(s, ZipArchiveMode.Read);
            long installed = uninstallerBytes;
            int count = uninstallerBytes > 0 ? 1 : 0;
            foreach (var e in zip.Entries)
            {
                if (string.IsNullOrEmpty(e.Name))
                    continue;
                installed += e.Length;
                count++;
            }
            return new PayloadStats(pkg + uninstallerBytes, installed, count, AppVersion);
        }
        catch
        {
            return new PayloadStats(0, 0, 0, string.Empty);
        }
    }

    public static string AppVersion
    {
        get
        {
            var v = typeof(InstallerEngine).Assembly.GetName().Version;
            return v == null ? "0.0.0" : $"{v.Major}.{v.Minor}.{v.Build}";
        }
    }

    /// <summary>是否已有 LstormPlayer 主程序在运行（安装/卸载前必须关闭，避免文件被占用）。</summary>
    public static bool IsAppRunning()
    {
        try
        {
            var current = Environment.ProcessId;
            string processName = Path.GetFileNameWithoutExtension(AppExeName);
            foreach (var p in Process.GetProcessesByName(processName))
            {
                try
                {
                    if (p.Id != current && !p.HasExited)
                        return true;
                }
                catch
                {
                    // 进程可能刚好退出
                }
            }
        }
        catch
        {
            // 查询失败时不阻塞安装
        }
        return false;
    }

    public static string NormalizeDirectory(string path) =>
        Path.GetFullPath(path.Trim().Trim('"')).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);

    /// <summary>
    /// 将「更改…」中选择的文件夹解析为最终安装目录：
    /// 所选文件夹本身已名为 LstormPlayer 时直接使用；否则在其下自动创建 LstormPlayer 子文件夹
    /// （例如选择 E:\ 时安装到 E:\LstormPlayer），避免要求用户先手动新建文件夹。
    /// </summary>
    public static string ResolveInstallDirFromSelection(string selectedPath)
    {
        if (string.IsNullOrWhiteSpace(selectedPath))
            throw new InvalidOperationException(T("安装位置无效，请选择一个普通文件夹。"));
        string normalized = NormalizeDirectory(selectedPath);
        // 盘符根目录（如 E:\）经 TrimEnd 后会变成 "E:"，Path.Combine 会拼成驱动器相对路径，需要补回分隔符
        if (normalized.Length == 2 && normalized[1] == ':')
            normalized += Path.DirectorySeparatorChar;
        string leaf = Path.GetFileName(normalized);
        if (string.Equals(leaf, DisplayName, StringComparison.OrdinalIgnoreCase))
            return NormalizeDirectory(normalized);
        return NormalizeDirectory(Path.Combine(normalized, DisplayName));
    }

    /// <summary>校验安装目录：拒绝系统关键位置与非空的无关联目录。</summary>
    public static void ValidateInstallDirectory(string normalizedDir, out bool isExistingInstall)
    {
        if (string.IsNullOrWhiteSpace(normalizedDir) || normalizedDir.Length <= 3)
            throw new InvalidOperationException(T("安装位置无效，请选择一个普通文件夹。"));

        string root = Path.GetPathRoot(normalizedDir)?.TrimEnd(Path.DirectorySeparatorChar) ?? string.Empty;
        if (string.Equals(normalizedDir, root, StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException(T("不能直接安装到磁盘根目录，请选择一个子文件夹。"));

        string windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
        if (!string.IsNullOrEmpty(windows) &&
            (string.Equals(normalizedDir, windows, StringComparison.OrdinalIgnoreCase) ||
             normalizedDir.StartsWith(windows + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)))
            throw new InvalidOperationException(T("不能安装到系统目录，请选择其他位置。"));

        string profile = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        if (!string.IsNullOrEmpty(profile) && string.Equals(normalizedDir, profile, StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException(T("请不要直接安装到用户主目录，请选择其下的子文件夹。"));

        string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
        string docs = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
        if ((!string.IsNullOrEmpty(desktop) && string.Equals(normalizedDir, desktop, StringComparison.OrdinalIgnoreCase)) ||
            (!string.IsNullOrEmpty(docs) && string.Equals(normalizedDir, docs, StringComparison.OrdinalIgnoreCase)))
            throw new InvalidOperationException(T("请不要直接安装到桌面或文档目录，请选择其下的子文件夹。"));

        isExistingInstall = File.Exists(Path.Combine(normalizedDir, AppExeName));
        if (!isExistingInstall && Directory.Exists(normalizedDir))
        {
            bool hasAny;
            try
            {
                hasAny = Directory.EnumerateFileSystemEntries(normalizedDir).Any();
            }
            catch (Exception ex)
            {
                throw new InvalidOperationException(F("无法访问所选文件夹：{0}", ex.Message));
            }
            if (hasAny)
                throw new InvalidOperationException(T("目标文件夹已存在其他文件且不是 LstormPlayer 安装目录。请选择其他位置，安装程序会在所选文件夹下自动创建 LstormPlayer 文件夹。"));
        }
    }

    public async Task InstallAsync(string installDir, bool desktopShortcut, IProgress<InstallProgress>? progress, CancellationToken ct)
    {
        if (IsAppRunning())
            throw new InvalidOperationException(T("检测到 LstormPlayer 正在运行。请先关闭所有 LstormPlayer 窗口，再重新安装。"));

        string root = NormalizeDirectory(installDir);
        ValidateInstallDirectory(root, out bool isExistingInstall);

        string selfPath = Environment.ProcessPath
                          ?? throw new InvalidOperationException(T("无法定位安装程序自身路径。"));
        string targetExe = Path.Combine(root, AppExeName);
        string targetUninstall = Path.Combine(root, UninstallExeName);
        long selfSize = new FileInfo(selfPath).Length;
        long uninstallerSize = UninstallerResourceSize;
        // 正式发布包内嵌独立的轻量卸载程序（而不是把整个安装器复制进去）；
        // 开发/测试构建没有内嵌卸载程序时退回复制安装器自身，保证功能仍可用。
        bool needCopySelf = uninstallerSize <= 0;
        long installedUninstallerBytes = needCopySelf ? selfSize : uninstallerSize;

        using var payloadStream = typeof(InstallerEngine).Assembly.GetManifestResourceStream(PayloadResourceName)
                                  ?? throw new InvalidOperationException(T("安装包数据缺失（payload.zip）。请重新下载安装程序。"));
        using var zip = new ZipArchive(payloadStream, ZipArchiveMode.Read);

        var files = zip.Entries.Where(e => !string.IsNullOrEmpty(e.Name)).ToList();
        if (files.Count == 0)
            throw new InvalidOperationException(T("安装包内容为空，无法安装。"));

        string? commonRoot = DetectCommonRoot(zip.Entries);
        long payloadBytes = files.Sum(e => e.Length);
        long totalBytes = payloadBytes + installedUninstallerBytes;
        var reporter = new Reporter(progress, totalBytes);

        try
        {
            await InstallCoreAsync(root, isExistingInstall, desktopShortcut, selfPath, targetExe, targetUninstall, needCopySelf, commonRoot, files, totalBytes, reporter, ct).ConfigureAwait(false);
        }
        catch
        {
            // 全新安装失败/取消：清掉本次创建的半成品目录，保证可以立即重试；
            // 覆盖升级失败时保留旧文件以便重试覆盖，不删除用户原有安装。
            if (!isExistingInstall)
                TryDeleteDirectory(root);
            throw;
        }

        reporter.Report(3, T("完成"), T("LstormPlayer 已安装完成"), 1.0, force: true);
    }

    private static async Task InstallCoreAsync(
        string root, bool isExistingInstall, bool desktopShortcut, string selfPath,
        string targetExe, string targetUninstall, bool needCopySelf,
        string? commonRoot, List<ZipArchiveEntry> files, long totalBytes, Reporter reporter, CancellationToken ct)
    {
        // ── 阶段 0：准备 ──
        reporter.Report(0, T("准备安装"), isExistingInstall ? T("检查已有安装并准备更新…") : T("准备安装目录…"), 0.01, force: true);
        ct.ThrowIfCancellationRequested();

        Directory.CreateDirectory(root);
        ct.ThrowIfCancellationRequested();

        // 写权限探测：尽早发现只读/无权限目录
        string probe = Path.Combine(root, ".lstormplayer-write-test-" + Guid.NewGuid().ToString("N"));
        try
        {
            await File.WriteAllBytesAsync(probe, new byte[] { 1 }, ct).ConfigureAwait(false);
        }
        catch (Exception ex) when (ex is UnauthorizedAccessException or IOException)
        {
            throw new InvalidOperationException(F("该位置没有写入权限：{0}", ex.Message), ex);
        }
        finally
        {
            try { if (File.Exists(probe)) File.Delete(probe); } catch { /* 忽略 */ }
        }

        string rootWithSep = root + Path.DirectorySeparatorChar;
        reporter.Report(1, T("复制文件"), F("正在释放 {0} 个文件…", files.Count), 0.04, force: true);

        // ── 阶段 1：复制文件（边解压边按字节回报进度） ──
        byte[] buffer = new byte[1024 * 1024];
        foreach (var entry in files)
        {
            ct.ThrowIfCancellationRequested();
            string rel = entry.FullName;
            if (commonRoot != null && rel.StartsWith(commonRoot, StringComparison.Ordinal))
                rel = rel.Substring(commonRoot.Length);
            rel = rel.Replace('/', Path.DirectorySeparatorChar).Replace('\\', Path.DirectorySeparatorChar).TrimStart(Path.DirectorySeparatorChar);
            if (rel.Length == 0)
                continue;

            string destPath = Path.GetFullPath(Path.Combine(root, rel));
            if (!destPath.StartsWith(rootWithSep, StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException(F("安装包包含非法路径：{0}", entry.FullName));

            string? destDir = Path.GetDirectoryName(destPath);
            if (!string.IsNullOrEmpty(destDir))
                Directory.CreateDirectory(destDir);

            await using (var src = entry.Open())
            await using (var dst = new FileStream(destPath, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 20, FileOptions.Asynchronous | FileOptions.SequentialScan))
            {
                int read;
                while ((read = await src.ReadAsync(buffer.AsMemory(0, buffer.Length), ct).ConfigureAwait(false)) > 0)
                {
                    await dst.WriteAsync(buffer.AsMemory(0, read), ct).ConfigureAwait(false);
                    reporter.BytesDone += read;
                    double frac = 0.04 + 0.82 * (reporter.BytesDone / (double)Math.Max(1, totalBytes));
                    reporter.Report(1, T("复制文件"), F("正在释放 {0}", Path.GetFileName(destPath)), frac);
                }
            }

            try { File.SetLastWriteTimeUtc(destPath, entry.LastWriteTime.UtcDateTime); } catch { /* 某些文件系统不支持，忽略 */ }
        }

        // ── 阶段 1b：写入卸载程序（优先使用内嵌的轻量卸载程序，回退为复制安装器自身） ──
        if (needCopySelf)
        {
            ct.ThrowIfCancellationRequested();
            reporter.Report(1, T("复制文件"), T("写入卸载程序…"), 0.04 + 0.82 * (reporter.BytesDone / (double)Math.Max(1, totalBytes)), force: true);
            await using var src = new FileStream(selfPath, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 20, FileOptions.Asynchronous | FileOptions.SequentialScan);
            await using var dst = new FileStream(targetUninstall, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 20, FileOptions.Asynchronous | FileOptions.SequentialScan);
            int read;
            while ((read = await src.ReadAsync(buffer.AsMemory(0, buffer.Length), ct).ConfigureAwait(false)) > 0)
            {
                await dst.WriteAsync(buffer.AsMemory(0, read), ct).ConfigureAwait(false);
                reporter.BytesDone += read;
                double frac = 0.04 + 0.82 * (reporter.BytesDone / (double)Math.Max(1, totalBytes));
                reporter.Report(1, T("复制文件"), T("写入卸载程序…"), frac);
            }
        }
        else
        {
            ct.ThrowIfCancellationRequested();
            reporter.Report(1, T("复制文件"), T("写入卸载程序…"), 0.04 + 0.82 * (reporter.BytesDone / (double)Math.Max(1, totalBytes)), force: true);
            using var uninst = typeof(InstallerEngine).Assembly.GetManifestResourceStream(UninstallerResourceName)
                               ?? throw new InvalidOperationException(T("安装包缺少卸载程序组件，请重新下载安装程序。"));
            await using var dst = new FileStream(targetUninstall, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 20, FileOptions.Asynchronous | FileOptions.SequentialScan);
            int read;
            while ((read = await uninst.ReadAsync(buffer.AsMemory(0, buffer.Length), ct).ConfigureAwait(false)) > 0)
            {
                await dst.WriteAsync(buffer.AsMemory(0, read), ct).ConfigureAwait(false);
                reporter.BytesDone += read;
                double frac = 0.04 + 0.82 * (reporter.BytesDone / (double)Math.Max(1, totalBytes));
                reporter.Report(1, T("复制文件"), T("写入卸载程序…"), frac);
            }
        }

        if (!File.Exists(targetExe))
            throw new InvalidOperationException(F("安装包中未找到 {0}，安装无法继续。", AppExeName));

        // ── 阶段 2：写入系统集成（快捷方式 + 卸载登记） ──
        ct.ThrowIfCancellationRequested();
        reporter.Report(2, T("写入系统集成"), T("创建开始菜单快捷方式…"), 0.90, force: true);
        string description = "LstormPlayer - 纯粹、本地、全格式的开源离线影音播放器";
        ShortcutHelper.CreateShortcut(ShortcutHelper.StartMenuShortcutPath, targetExe, root, description, targetExe);

        ct.ThrowIfCancellationRequested();
        if (desktopShortcut)
        {
            reporter.Report(2, T("写入系统集成"), T("创建桌面快捷方式…"), 0.93, force: true);
            ShortcutHelper.CreateShortcut(ShortcutHelper.DesktopShortcutPath, targetExe, root, description, targetExe);
        }
        else if (ShortcutHelper.IsShortcutFor(ShortcutHelper.DesktopShortcutPath, targetExe))
        {
            ShortcutHelper.TryDeleteShortcut(ShortcutHelper.DesktopShortcutPath);
        }

        ct.ThrowIfCancellationRequested();
        reporter.Report(2, T("写入系统集成"), T("登记卸载信息…"), 0.96, force: true);
        WriteUninstallRegistration(root, targetExe, targetUninstall, totalBytes);

        ct.ThrowIfCancellationRequested();
        reporter.Report(2, T("写入系统集成"), T("注册默认打开方式与文件关联…"), 0.98, force: true);
        RegisterFileAssociations(targetExe);
    }

    public async Task UninstallAsync(string installDir, bool removeUserData, IProgress<UninstallProgress>? progress, CancellationToken ct)
    {
        string root = NormalizeDirectory(installDir);
        if (!File.Exists(Path.Combine(root, AppExeName)))
            throw new InvalidOperationException(T("未找到 LstormPlayer 安装目录，无法卸载。"));
        if (IsAppRunning())
            throw new InvalidOperationException(T("检测到 LstormPlayer 正在运行。请先关闭所有 LstormPlayer 窗口，再卸载。"));

        string selfPath = Environment.ProcessPath ?? string.Empty;
        var sw = Stopwatch.StartNew();
        double lastReport = -1;
        void Report(double frac, int step, string stage, string detail, bool force = false)
        {
            double now = sw.Elapsed.TotalSeconds;
            if (!force && step == 1 && now - lastReport < 0.045)
                return;
            lastReport = now;
            progress?.Report(new UninstallProgress(Math.Clamp(frac, 0, 1), step, stage, detail));
        }

        Report(0.01, 0, T("准备卸载"), T("正在检查安装目录…"), force: true);
        ct.ThrowIfCancellationRequested();

        var allFiles = Directory.EnumerateFiles(root, "*", SearchOption.AllDirectories).ToList();
        // 卸载程序自身（以及它运行时从安装目录加载的系统/渲染 DLL，如 d3dcompiler_47.dll）会被当前进程占用，
        // 无法在进程存活时删除；这些文件不列为失败项，交由窗口关闭后的目录自清理统一移除。
        var selfLockedFiles = GetSelfLoadedFiles(root);
        bool IsSelfLocked(string path) => SamePath(path, selfPath) || selfLockedFiles.Contains(SafeFullPath(path));
        long totalBytes = 0;
        foreach (var f in allFiles)
        {
            if (IsSelfLocked(f))
                continue;
            try { totalBytes += new FileInfo(f).Length; } catch { /* 忽略 */ }
        }

        long doneBytes = 0;
        var failures = new List<string>();
        Report(0.04, 1, T("移除文件"), T("正在移除程序文件…"), force: true);

        foreach (var file in allFiles)
        {
            ct.ThrowIfCancellationRequested();
            long len = 0;
            try { len = new FileInfo(file).Length; } catch { /* 忽略 */ }

            // 卸载程序自身（当前进程的可执行文件）与当前进程已加载的安装目录 DLL 保留到最后由 cmd 删除
            if (IsSelfLocked(file))
                continue;

            try
            {
                File.SetAttributes(file, FileAttributes.Normal);
                File.Delete(file);
            }
            catch (Exception ex)
            {
                failures.Add($"{Path.GetFileName(file)}（{ex.Message}）");
            }

            doneBytes += len;
            Report(0.04 + 0.80 * (doneBytes / (double)Math.Max(1, totalBytes)), 1, T("移除文件"), F("正在移除 {0}", Path.GetFileName(file)));
        }

        // 删除空子目录（保留根目录与正在运行的卸载程序）
        try
        {
            foreach (var dir in Directory.EnumerateDirectories(root, "*", SearchOption.AllDirectories)
                         .OrderByDescending(d => d.Length))
            {
                ct.ThrowIfCancellationRequested();
                if (SamePath(dir, root))
                    continue;
                try
                {
                    if (!Directory.EnumerateFileSystemEntries(dir).Any())
                        Directory.Delete(dir, false);
                }
                catch
                {
                    // 目录中仍有保留文件（例如自删中的 uninstall.exe）时忽略
                }
            }
        }
        catch
        {
            // 枚举失败时忽略
        }

        ct.ThrowIfCancellationRequested();
        Report(0.88, 2, T("清理登记"), T("移除快捷方式与卸载登记…"), force: true);
        ShortcutHelper.TryDeleteShortcut(ShortcutHelper.StartMenuShortcutPath);
        ShortcutHelper.TryDeleteShortcut(ShortcutHelper.DesktopShortcutPath);
        try
        {
            Registry.CurrentUser.DeleteSubKeyTree(UninstallRegSubKey, throwOnMissingSubKey: false);
        }
        catch (Exception ex)
        {
            failures.Add(F("卸载登记（{0}）", ex.Message));
        }

        try
        {
            UnregisterFileAssociations();
        }
        catch (Exception ex)
        {
            failures.Add(F("文件关联（{0}）", ex.Message));
        }

        if (removeUserData)
        {
            ct.ThrowIfCancellationRequested();
            Report(0.94, 2, T("清理登记"), T("移除设置、播放记录与本地缓存…"), force: true);
            foreach (var dataDir in UserDataDirs)
            {
                if (!Directory.Exists(dataDir))
                    continue;
                if (!TryDeleteDirectory(dataDir))
                    failures.Add(F("用户数据目录（{0}，部分文件可能正被占用）", dataDir));
            }
            // 若 <Roaming>/<Local>\LstormPlayer Open Source Project 已空，一并移除空壳目录
            TryDeleteEmptyDirectory(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), CompanyFolderName));
            TryDeleteEmptyDirectory(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), CompanyFolderName));
        }

        // 为“完成”界面稍作停顿，避免进度条瞬间跳完；取消时立即返回
        try { await Task.Delay(220, ct).ConfigureAwait(false); } catch (OperationCanceledException) { throw; }

        Report(1.0, 3, T("完成"), T("程序文件已移除，关闭窗口后将清理安装目录"), force: true);

        if (failures.Count > 0)
            throw new IOException(F("以下项目未能完全移除：{0}", "\n" + string.Join("\n", failures)));
    }

    public static void WriteUninstallRegistration(string root, string exePath, string uninstallExePath, long totalBytes)
    {
        using var key = Registry.CurrentUser.CreateSubKey(UninstallRegSubKey, writable: true)
                        ?? throw new InvalidOperationException(T("无法写入当前用户的卸载登记信息。"));
        key.SetValue("DisplayName", DisplayName, RegistryValueKind.String);
        key.SetValue("DisplayVersion", AppVersion, RegistryValueKind.String);
        key.SetValue("Publisher", Publisher, RegistryValueKind.String);
        key.SetValue("DisplayIcon", exePath + ",0", RegistryValueKind.String);
        key.SetValue("InstallLocation", root, RegistryValueKind.String);
        key.SetValue("UninstallString", $"\"{uninstallExePath}\" --uninstall", RegistryValueKind.String);
        key.SetValue("NoModify", 1, RegistryValueKind.DWord);
        key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
        key.SetValue("InstallDate", DateTime.Now.ToString("yyyyMMdd"), RegistryValueKind.String);
        try
        {
            key.SetValue("EstimatedSize", (int)Math.Max(1, Math.Min(int.MaxValue, totalBytes / 1024)), RegistryValueKind.DWord);
        }
        catch
        {
            // 文件过大时忽略大小估算
        }
        key.SetValue("Comments", "纯粹、本地、全格式的开源离线影音播放器（支持硬件加速与多种播放列表）", RegistryValueKind.String);
        key.SetValue("URLInfoAbout", "https://github.com/looomix/LstormPlayer", RegistryValueKind.String);
    }

    // ── 文件关联：安装时登记为默认打开方式，卸载时恢复/清理 ──

    private const string AssociationDescription = "LstormPlayer 媒体文件";

    /// <summary>
    /// 将 LstormPlayer 登记为所有兼容音视频格式（视频 32 种 + 音频 24 种）的默认打开方式：
    /// 1) 写入 ProgId（LstormPlayer.Media）的图标与打开命令；
    /// 2) 写入 Applications\lstormplayer.exe\SupportedTypes 与每个扩展名的 OpenWithProgids（“打开方式”列表）；
    /// 3) 写入 RegisteredApplications + Capabilities（Windows 设置 → 默认应用 中可一键设置）；
    /// 4) 在 HKCU\Software\Classes\.ext 写入默认 ProgId（对尚未建立 UserChoice 的扩展名立即生效），
    ///    并备份原有默认值，卸载时按备份恢复。
    /// Windows 10/11 对已存在 UserChoice 的扩展名有哈希保护，无法由程序静默改写，此时会显示在“打开方式”与默认应用列表中。
    /// </summary>
    public static void RegisterFileAssociations(string exePath)
    {
        if (string.IsNullOrWhiteSpace(exePath))
            throw new InvalidOperationException(T("无法注册文件关联：可执行文件路径为空。"));

        using (var progKey = Registry.CurrentUser.CreateSubKey($@"Software\Classes\{ProgId}", writable: true)
                             ?? throw new InvalidOperationException(T("无法写入文件关联登记。")))
        {
            progKey.SetValue(string.Empty, AssociationDescription, RegistryValueKind.String);
            progKey.SetValue("FriendlyTypeName", AssociationDescription, RegistryValueKind.String);
            using (var iconKey = progKey.CreateSubKey("DefaultIcon", writable: true))
                iconKey.SetValue(string.Empty, $"{exePath},0", RegistryValueKind.String);
            using (var openKey = progKey.CreateSubKey(@"shell\open", writable: true))
            {
                openKey.SetValue(string.Empty, "open", RegistryValueKind.String);
                using var cmdKey = openKey.CreateSubKey("command", writable: true);
                cmdKey.SetValue(string.Empty, $"\"{exePath}\" \"%1\"", RegistryValueKind.String);
            }
        }

        using (var appKey = Registry.CurrentUser.CreateSubKey(ApplicationsRegSubKey, writable: true)
                            ?? throw new InvalidOperationException(T("无法登记打开方式。")))
        {
            appKey.SetValue("FriendlyAppName", DisplayName, RegistryValueKind.String);
            using (var iconKey = appKey.CreateSubKey("DefaultIcon", writable: true))
                iconKey.SetValue(string.Empty, $"{exePath},0", RegistryValueKind.String);
            using (var openKey = appKey.CreateSubKey(@"shell\open", writable: true))
            {
                openKey.SetValue(string.Empty, "open", RegistryValueKind.String);
                using var cmdKey = openKey.CreateSubKey("command", writable: true);
                cmdKey.SetValue(string.Empty, $"\"{exePath}\" \"%1\"", RegistryValueKind.String);
            }
            using var supported = appKey.CreateSubKey("SupportedTypes", writable: true);
            foreach (var ext in AssociatedExtensions)
                supported.SetValue(ext, string.Empty, RegistryValueKind.String);
        }

        using (var caps = Registry.CurrentUser.CreateSubKey(CapabilitiesRelPath, writable: true)
                          ?? throw new InvalidOperationException(T("无法写入默认应用能力登记。")))
        {
            caps.SetValue("ApplicationName", DisplayName, RegistryValueKind.String);
            caps.SetValue("ApplicationDescription", "纯粹、本地、全格式的开源离线影音播放器", RegistryValueKind.String);
            caps.SetValue("ApplicationIcon", $"{exePath},0", RegistryValueKind.String);
            using var fa = caps.CreateSubKey("FileAssociations", writable: true);
            foreach (var ext in AssociatedExtensions)
                fa.SetValue(ext, ProgId, RegistryValueKind.String);
        }

        using (var registered = Registry.CurrentUser.CreateSubKey(RegisteredApplicationsKey, writable: true)
                                ?? throw new InvalidOperationException(T("无法登记默认应用列表。")))
            registered.SetValue(DisplayName, CapabilitiesRelPath, RegistryValueKind.String);

        using var backup = Registry.CurrentUser.CreateSubKey(AssociationBackupSubKey, writable: true);
        foreach (var ext in AssociatedExtensions)
        {
            using var extKey = Registry.CurrentUser.CreateSubKey($@"Software\Classes\{ext}", writable: true);
            if (extKey == null)
                continue;
            string? currentDefault = extKey.GetValue(string.Empty) as string;
            if (!string.Equals(currentDefault, ProgId, StringComparison.OrdinalIgnoreCase))
            {
                // 首次接管时备份原有默认 ProgId（含“原本没有默认值”的情况）
                if (backup.GetValue(ext) == null)
                    backup.SetValue(ext, currentDefault ?? string.Empty, RegistryValueKind.String);
                extKey.SetValue(string.Empty, ProgId, RegistryValueKind.String);
            }
            using var openWith = extKey.CreateSubKey("OpenWithProgids", writable: true);
            openWith.SetValue(ProgId, string.Empty, RegistryValueKind.String);
        }

        NotifyShellAssociationChanged();
    }

    /// <summary>卸载时清理 LstormPlayer 的文件关联登记，并尽量恢复安装前的默认 ProgId。</summary>
    public static void UnregisterFileAssociations()
    {
        string?[] backupValues = new string?[AssociatedExtensions.Count];
        bool hasBackup = false;
        try
        {
            using var backup = Registry.CurrentUser.OpenSubKey(AssociationBackupSubKey, writable: false);
            if (backup != null)
            {
                hasBackup = true;
                for (int i = 0; i < AssociatedExtensions.Count; i++)
                    backupValues[i] = backup.GetValue(AssociatedExtensions[i]) as string;
            }
        }
        catch
        {
            // 读取备份失败时仍继续清理
        }

        for (int i = 0; i < AssociatedExtensions.Count; i++)
        {
            string ext = AssociatedExtensions[i];
            try
            {
                using var extKey = Registry.CurrentUser.OpenSubKey($@"Software\Classes\{ext}", writable: true);
                if (extKey == null)
                    continue;
                string? current = extKey.GetValue(string.Empty) as string;
                if (string.Equals(current, ProgId, StringComparison.OrdinalIgnoreCase))
                {
                    if (hasBackup && backupValues[i] is string old)
                    {
                        if (string.IsNullOrEmpty(old))
                            extKey.DeleteValue(string.Empty, throwOnMissingValue: false);
                        else
                            extKey.SetValue(string.Empty, old, RegistryValueKind.String);
                    }
                    else
                    {
                        extKey.DeleteValue(string.Empty, throwOnMissingValue: false);
                    }
                }
                using var openWith = extKey.OpenSubKey("OpenWithProgids", writable: true);
                openWith?.DeleteValue(ProgId, throwOnMissingValue: false);
            }
            catch
            {
                // 单个扩展名清理失败不影响其余扩展名
            }
        }

        try { Registry.CurrentUser.DeleteSubKeyTree($@"Software\Classes\{ProgId}", throwOnMissingSubKey: false); } catch { /* 忽略 */ }
        try { Registry.CurrentUser.DeleteSubKeyTree(ApplicationsRegSubKey, throwOnMissingSubKey: false); } catch { /* 忽略 */ }
        try { Registry.CurrentUser.DeleteSubKeyTree(AppRegRoot, throwOnMissingSubKey: false); } catch { /* 忽略 */ }
        try
        {
            using var registered = Registry.CurrentUser.OpenSubKey(RegisteredApplicationsKey, writable: true);
            registered?.DeleteValue(DisplayName, throwOnMissingValue: false);
        }
        catch
        {
            // 忽略
        }

        NotifyShellAssociationChanged();
    }

    private const int SHCNE_ASSOCCHANGED = 0x08000000;
    private const uint SHCNF_IDLIST = 0x0000;

    [DllImport("shell32.dll")]
    private static extern void SHChangeNotify(int wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);

    private static void NotifyShellAssociationChanged()
    {
        try { SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, IntPtr.Zero, IntPtr.Zero); } catch { /* 忽略 */ }
    }

    public static bool TryDeleteDirectory(string dir)
    {
        try
        {
            if (!Directory.Exists(dir))
                return true;
            foreach (var f in Directory.EnumerateFiles(dir, "*", SearchOption.AllDirectories))
            {
                try { File.SetAttributes(f, FileAttributes.Normal); } catch { /* 忽略 */ }
            }
            Directory.Delete(dir, recursive: true);
            return true;
        }
        catch
        {
            return false;
        }
    }

    private static void TryDeleteEmptyDirectory(string dir)
    {
        try
        {
            if (Directory.Exists(dir) && !Directory.EnumerateFileSystemEntries(dir).Any())
                Directory.Delete(dir, recursive: false);
        }
        catch
        {
            // 忽略
        }
    }

    /// <summary>当前进程从安装目录加载的文件（例如 Avalonia 渲染时加载的 d3dcompiler_47.dll）。</summary>
    private static HashSet<string> GetSelfLoadedFiles(string root)
    {
        var result = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        try
        {
            string rootWithSep = root.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar) + Path.DirectorySeparatorChar;
            foreach (ProcessModule module in Process.GetCurrentProcess().Modules)
            {
                string? fileName = module.FileName;
                if (string.IsNullOrEmpty(fileName))
                    continue;
                try
                {
                    string full = Path.GetFullPath(fileName);
                    if (full.StartsWith(rootWithSep, StringComparison.OrdinalIgnoreCase))
                        result.Add(full);
                }
                catch
                {
                    // 忽略无效模块路径
                }
            }
        }
        catch
        {
            // 枚举模块失败时退化为仅跳过卸载程序自身
        }
        return result;
    }

    private static string SafeFullPath(string path)
    {
        try { return Path.GetFullPath(path); } catch { return path; }
    }

    private static bool SamePath(string a, string b)
    {
        try
        {
            return string.Equals(Path.GetFullPath(a), Path.GetFullPath(b), StringComparison.OrdinalIgnoreCase);
        }
        catch
        {
            return false;
        }
    }

    /// <summary>如果 zip 所有条目都在同一个顶层目录中，返回带结尾分隔符的前缀（如 "LstormPlayer-2.3.2-windows-x64/"）。</summary>
    public static string? DetectCommonRoot(IReadOnlyCollection<ZipArchiveEntry> entries)
    {
        if (entries.Count == 0)
            return null;
        string? first = null;
        foreach (var e in entries)
        {
            string name = e.FullName.Replace('\\', '/');
            int idx = name.IndexOf('/');
            if (idx <= 0)
                return null;
            string seg = name.Substring(0, idx + 1);
            if (first == null)
                first = seg;
            else if (!string.Equals(first, seg, StringComparison.Ordinal))
                return null;
        }
        return first;
    }

    /// <summary>供测试注入：把某个安装目录从 zip 条目路径映射到目标路径（含 zip-slip 防护）。</summary>
    public static string? ResolveEntryDestination(string root, string? commonRoot, string entryFullName)
    {
        string rootWithSep = root.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar) + Path.DirectorySeparatorChar;
        string rel = entryFullName;
        if (commonRoot != null && rel.StartsWith(commonRoot, StringComparison.Ordinal))
            rel = rel.Substring(commonRoot.Length);
        rel = rel.Replace('/', Path.DirectorySeparatorChar).Replace('\\', Path.DirectorySeparatorChar).TrimStart(Path.DirectorySeparatorChar);
        if (rel.Length == 0)
            return null;
        string destPath = Path.GetFullPath(Path.Combine(root, rel));
        if (!destPath.StartsWith(rootWithSep, StringComparison.OrdinalIgnoreCase))
            return null;
        return destPath;
    }

    private sealed class Reporter
    {
        private readonly IProgress<InstallProgress>? _progress;
        private readonly Stopwatch _sw;
        private double _lastReportAt = -1;
        private int _lastStep = -1;
        public long BytesDone;
        public long BytesTotal { get; }

        public Reporter(IProgress<InstallProgress>? progress, long totalBytes)
        {
            _progress = progress;
            BytesTotal = totalBytes;
            _sw = Stopwatch.StartNew();
        }

        public void Report(int step, string stage, string detail, double fraction, bool force = false)
        {
            if (_progress == null)
                return;
            double now = _sw.Elapsed.TotalSeconds;
            if (!force && step == _lastStep && now - _lastReportAt < 0.045)
                return;
            _lastReportAt = now;
            _lastStep = step;
            double speed = now > 0.25 ? BytesDone / now : 0;
            _progress.Report(new InstallProgress(
                Math.Clamp(fraction, 0, 1),
                step,
                stage,
                detail,
                BytesDone,
                BytesTotal,
                speed));
        }
    }
}