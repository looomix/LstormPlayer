using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;

namespace LstormPlayer.Setup;

using static LstormPlayer.Setup.InstallerL10n;

/// <summary>创建/删除 .lnk 快捷方式，以及卸载完成后的目录自清理。</summary>
public static class ShortcutHelper
{
    public const string AppDisplayName = "LstormPlayer";
    public const string AppExeName = "lstormplayer.exe";
    public const string UninstallExeName = "uninstall.exe";

    public static string StartMenuShortcutPath =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "LstormPlayer.lnk");

    public static string DesktopShortcutPath =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "LstormPlayer.lnk");

    /// <summary>创建指向目标程序的快捷方式；失败时抛出异常，由调用方决定是否中断安装。</summary>
    public static void CreateShortcut(string shortcutPath, string targetPath, string workingDirectory, string description, string iconPath)
    {
        var dir = Path.GetDirectoryName(shortcutPath);
        if (!string.IsNullOrEmpty(dir))
            Directory.CreateDirectory(dir);

        // 已存在同名快捷方式时先删除，避免 COM Save 失败
        try
        {
            if (File.Exists(shortcutPath))
                File.Delete(shortcutPath);
        }
        catch
        {
            // 交给下面的保存逻辑报错
        }

        try
        {
            CreateWithShellLink(shortcutPath, targetPath, workingDirectory, description, iconPath);
        }
        catch
        {
            // 某些精简版系统/受控环境对 ShellLink COM 接口调用受限，退回 WScript.Shell（仍是本地 COM，无网络）
            CreateWithWScript(shortcutPath, targetPath, workingDirectory, description, iconPath);
        }
    }

    public static bool IsShortcutFor(string shortcutPath, string expectedTargetPath)
    {
        try
        {
            if (!File.Exists(shortcutPath))
                return false;
            var link = (IShellLinkW)new ShellLink();
            ((IPersistFile)link).Load(shortcutPath, 0);
            var sb = new StringBuilder(1024);
            link.GetPath(sb, sb.Capacity, IntPtr.Zero, 0);
            var target = sb.ToString();
            if (string.IsNullOrEmpty(target))
                return false;
            return string.Equals(Path.GetFullPath(target), Path.GetFullPath(expectedTargetPath), StringComparison.OrdinalIgnoreCase);
        }
        catch
        {
            return false;
        }
    }

    public static void TryDeleteShortcut(string shortcutPath)
    {
        try
        {
            if (File.Exists(shortcutPath))
                File.Delete(shortcutPath);
        }
        catch
        {
            // 清理失败不影响主流程
        }
    }

    /// <summary>启动一个隐藏 cmd，等待约 2 秒后删除安装目录（卸载器自身正在运行，无法立即删除自己所在目录）。</summary>
    public static void ScheduleDirectoryCleanup(string directory)
    {
        try
        {
            var dir = Path.GetFullPath(directory).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
            if (dir.Length <= 3)
                return;

            var psi = new ProcessStartInfo
            {
                FileName = "cmd.exe",
                UseShellExecute = false,
                CreateNoWindow = true,
                WindowStyle = ProcessWindowStyle.Hidden,
                WorkingDirectory = Environment.GetFolderPath(Environment.SpecialFolder.System)
            };
            // 注意：这里必须手写 Arguments（不能用 ArgumentList）。ArgumentList 会把含空格/引号的整条命令
            // 用反斜杠转义引号包一层，而 cmd.exe 不认反斜杠转义；配合 /s 由 cmd 自己剥掉最外层引号，
            // 才能正确执行「延时后递归删除安装目录」且兼容带空格的安装路径。
            // ping 仅作本机延时（不发起任何外网请求）。
            psi.Arguments = $"/d /s /c \"ping -n 2 127.0.0.1 >nul & rmdir /s /q \"{dir}\"\"";
            Process.Start(psi);
        }
        catch
        {
            // 清理失败时留给用户手动删除
        }
    }

    private static void CreateWithShellLink(string shortcutPath, string targetPath, string workingDirectory, string description, string iconPath)
    {
        var link = (IShellLinkW)new ShellLink();
        try
        {
            link.SetPath(targetPath);
            link.SetWorkingDirectory(workingDirectory);
            link.SetDescription(description);
            link.SetIconLocation(iconPath, 0);
            link.SetShowCmd(1);
            ((IPersistFile)link).Save(shortcutPath, true);
        }
        finally
        {
            Marshal.FinalReleaseComObject(link);
        }
    }

    private static void CreateWithWScript(string shortcutPath, string targetPath, string workingDirectory, string description, string iconPath)
    {
        var shellType = Type.GetTypeFromProgID("WScript.Shell")
                        ?? throw new InvalidOperationException(T("系统未注册 WScript.Shell，无法创建快捷方式。"));
        object? shell = null;
        object? shortcut = null;
        try
        {
            shell = Activator.CreateInstance(shellType)
                    ?? throw new InvalidOperationException(T("无法创建 WScript.Shell 对象。"));
            shortcut = shellType.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { shortcutPath })
                       ?? throw new InvalidOperationException(T("无法创建快捷方式对象。"));
            var scType = shortcut.GetType();
            scType.InvokeMember("TargetPath", BindingFlags.SetProperty, null, shortcut, new object[] { targetPath });
            scType.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, shortcut, new object[] { workingDirectory });
            scType.InvokeMember("Description", BindingFlags.SetProperty, null, shortcut, new object[] { description });
            scType.InvokeMember("IconLocation", BindingFlags.SetProperty, null, shortcut, new object[] { iconPath + ",0" });
            scType.InvokeMember("Save", BindingFlags.InvokeMethod, null, shortcut, null);
        }
        finally
        {
            if (shortcut != null)
                Marshal.FinalReleaseComObject(shortcut);
            if (shell != null)
                Marshal.FinalReleaseComObject(shell);
        }
    }

    [ComImport]
    [Guid("00021401-0000-0000-C000-000000000046")]
    private class ShellLink
    {
    }

    [ComImport]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    [Guid("000214F9-0000-0000-C000-000000000046")]
    private interface IShellLinkW
    {
        void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszFile, int cchMaxPath, IntPtr pfd, int fFlags);
        void GetIDList(out IntPtr ppidl);
        void SetIDList(IntPtr pidl);
        void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszName, int cchMaxName);
        void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string pszName);
        void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszDir, int cchMaxPath);
        void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string pszDir);
        void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszArgs, int cchMaxPath);
        void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string pszArgs);
        void GetHotkey(out short pwHotkey);
        void SetHotkey(short wHotkey);
        void GetShowCmd(out int piShowCmd);
        void SetShowCmd(int iShowCmd);
        void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszIconPath, int cchIconPath, out int piIcon);
        void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string pszIconPath, int iIcon);
        void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string pszPathRel, int dwReserved);
        void Resolve(IntPtr hwnd, int fFlags);
        void SetPath([MarshalAs(UnmanagedType.LPWStr)] string pszFile);
    }

    [ComImport]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    [Guid("0000010b-0000-0000-C000-000000000046")]
    private interface IPersistFile
    {
        void GetClassID(out Guid pClassID);
        [PreserveSig]
        int IsDirty();
        void Load([MarshalAs(UnmanagedType.LPWStr)] string pszFileName, uint dwMode);
        void Save([MarshalAs(UnmanagedType.LPWStr)] string pszFileName, [MarshalAs(UnmanagedType.Bool)] bool fRemember);
        void SaveCompleted([MarshalAs(UnmanagedType.LPWStr)] string pszFileName);
        void GetCurFile([MarshalAs(UnmanagedType.LPWStr)] out string ppszFileName);
    }
}