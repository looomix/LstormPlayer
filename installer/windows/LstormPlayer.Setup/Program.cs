using System;
using System.IO;
using System.Linq;
using Avalonia;

namespace LstormPlayer.Setup;

internal static class Program
{
    public static string[] StartupArgs { get; private set; } = Array.Empty<string>();

    [STAThread]
    public static int Main(string[] args)
    {
        StartupArgs = args ?? Array.Empty<string>();
        // 安装目录里的 uninstall.exe 无论是否带参数（例如从资源管理器双击、从「设置 → 应用」卸载）
        // 都直接进入卸载模式；显式传入 --install 时仍可当安装程序使用。
        string exeName = Path.GetFileNameWithoutExtension(Environment.ProcessPath) ?? string.Empty;
        if (exeName.Equals("uninstall", StringComparison.OrdinalIgnoreCase)
            && !StartupArgs.Any(a => string.Equals(a, "--uninstall", StringComparison.OrdinalIgnoreCase)
                                     || string.Equals(a, "--install", StringComparison.OrdinalIgnoreCase)))
        {
            StartupArgs = StartupArgs.Concat(new[] { "--uninstall" }).ToArray();
        }
        return BuildAvaloniaApp().StartWithClassicDesktopLifetime(StartupArgs);
    }

    public static AppBuilder BuildAvaloniaApp() =>
        AppBuilder.Configure<App>()
            .UsePlatformDetect()
            .LogToTrace();
}