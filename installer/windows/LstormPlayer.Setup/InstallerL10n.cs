using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.Json;

namespace LstormPlayer.Setup;

/// <summary>安装器界面可选语言（顺序与播放器应用内语言列表保持一致）。</summary>
public sealed record InstallerLanguage(string Code, string NativeName, bool IsRtl = false);

/// <summary>
/// 安装程序界面多语言支持：仅作用于安装器/卸载器自身的界面文案，
/// 不读写也不修改播放器内部的语言设置模块。
/// 翻译表来自内嵌资源 Assets/i18n.json（键为简体中文原文）。
/// </summary>
public static class InstallerL10n
{
    public static readonly IReadOnlyList<InstallerLanguage> Languages = new[]
    {
        new InstallerLanguage("zh", "简体中文"),
        new InstallerLanguage("zh-Hant", "繁體中文"),
        new InstallerLanguage("en", "English"),
        new InstallerLanguage("ko", "한국어"),
        new InstallerLanguage("ja", "日本語"),
        new InstallerLanguage("ru", "Русский"),
        new InstallerLanguage("de", "Deutsch"),
        new InstallerLanguage("fr", "Français"),
        new InstallerLanguage("es", "Español"),
        new InstallerLanguage("ar", "العربية", IsRtl: true),
    };

    private static readonly IReadOnlyDictionary<string, Dictionary<string, string>> Tables = LoadTables();

    public static string CurrentCode { get; private set; } = "zh";

    public static bool IsRtl => CurrentCode == "ar";

    public static void SetLanguage(string code)
    {
        CurrentCode = Languages.Any(l => l.Code == code) ? code : "zh";
    }

    public static InstallerLanguage CurrentLanguage =>
        Languages.FirstOrDefault(l => l.Code == CurrentCode) ?? Languages[0];

    /// <summary>按系统界面语言选择安装器初始下拉项（仍会先显示语言选择页让用户确认）。</summary>
    public static string DetectDefaultLanguage()
    {
        try
        {
            string name = CultureInfo.CurrentUICulture.Name.ToLowerInvariant();
            if (name.StartsWith("zh"))
                return name.Contains("hant") || name.Contains("tw") || name.Contains("hk") || name.Contains("mo")
                    ? "zh-Hant"
                    : "zh";
            if (name.StartsWith("ja")) return "ja";
            if (name.StartsWith("ko")) return "ko";
            if (name.StartsWith("ru")) return "ru";
            if (name.StartsWith("de")) return "de";
            if (name.StartsWith("fr")) return "fr";
            if (name.StartsWith("es")) return "es";
            if (name.StartsWith("ar")) return "ar";
            if (name.StartsWith("en")) return "en";
        }
        catch
        {
            // 获取系统语言失败时回退简体中文
        }
        return "zh";
    }

    /// <summary>翻译界面文案；未翻译时依次回退英文、简体中文原文。</summary>
    public static string T(string key)
    {
        if (CurrentCode == "zh")
            return key;
        if (Tables.TryGetValue(CurrentCode, out var table) && table.TryGetValue(key, out var value) && !string.IsNullOrEmpty(value))
            return value;
        if (Tables.TryGetValue("en", out var en) && en.TryGetValue(key, out var fallback) && !string.IsNullOrEmpty(fallback))
            return fallback;
        return key;
    }

    /// <summary>翻译带 {0}/{1} 占位符的文案。</summary>
    public static string F(string key, params object?[] args)
    {
        try
        {
            return string.Format(CultureInfo.InvariantCulture, T(key), args);
        }
        catch (FormatException)
        {
            return T(key);
        }
    }

    private static IReadOnlyDictionary<string, Dictionary<string, string>> LoadTables()
    {
        try
        {
            using var stream = typeof(InstallerL10n).Assembly.GetManifestResourceStream("i18n.json");
            if (stream == null)
                return new Dictionary<string, Dictionary<string, string>>();
            var parsed = JsonSerializer.Deserialize<Dictionary<string, Dictionary<string, string>>>(stream);
            return parsed ?? new Dictionary<string, Dictionary<string, string>>();
        }
        catch
        {
            // 资源异常时回退简体中文，不影响安装流程
            return new Dictionary<string, Dictionary<string, string>>();
        }
    }
}
