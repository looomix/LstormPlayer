// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';

import 'models.dart';

/// 三套皮肤：向早年暴风影音的经典蓝银配色致敬，但全部重新设计。
class StormPalette extends ThemeExtension<StormPalette> {
  const StormPalette({
    required this.id,
    required this.label,
    required this.description,
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.titleBar,
    required this.accent,
    required this.accentAlt,
    required this.textPrimary,
    required this.textSecondary,
    required this.divider,
    required this.danger,
    required this.isDark,
  });

  final String id;
  final String label;
  final String description;
  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color titleBar;
  final Color accent;
  final Color accentAlt;
  final Color textPrimary;
  final Color textSecondary;
  final Color divider;
  final Color danger;
  final bool isDark;

  /// 播放按钮 / 主按钮使用的品牌渐变。
  List<Color> get brandGradient => [accent, accentAlt];

  static const StormPalette classicBlue = StormPalette(
    id: kSkinClassicBlue,
    label: '经典蓝',
    description: '深蓝夜幕 + 电光青，经典播放器气质',
    brightness: Brightness.dark,
    background: Color(0xFF0A1220),
    surface: Color(0xFF111D31),
    surfaceAlt: Color(0xFF1A2A44),
    titleBar: Color(0xFF0D1829),
    accent: Color(0xFF2EA8FF),
    accentAlt: Color(0xFF00D8FF),
    textPrimary: Color(0xFFF1F6FF),
    textSecondary: Color(0xFF8FA3C0),
    divider: Color(0xFF1E3050),
    danger: Color(0xFFFF5C63),
    isDark: true,
  );

  static const StormPalette midnight = StormPalette(
    id: kSkinMidnight,
    label: '暗夜黑',
    description: '中性深灰，专注观影不抢画面',
    brightness: Brightness.dark,
    background: Color(0xFF101114),
    surface: Color(0xFF181A1F),
    surfaceAlt: Color(0xFF23262E),
    titleBar: Color(0xFF131418),
    accent: Color(0xFF5B8DEF),
    accentAlt: Color(0xFF8FB8FF),
    textPrimary: Color(0xFFF5F6F8),
    textSecondary: Color(0xFF9A9EA9),
    divider: Color(0xFF2A2D35),
    danger: Color(0xFFFF5C5C),
    isDark: true,
  );

  static const StormPalette anniversary = StormPalette(
    id: kSkinAnniversary,
    label: '十周年银',
    description: '银白拉丝质感，明亮清爽',
    brightness: Brightness.light,
    background: Color(0xFFEDF2F8),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFE3EBF5),
    titleBar: Color(0xFFF6F9FD),
    accent: Color(0xFF0A6EDB),
    accentAlt: Color(0xFF12A8EC),
    textPrimary: Color(0xFF14202E),
    textSecondary: Color(0xFF5A6B80),
    divider: Color(0xFFD3DEEB),
    danger: Color(0xFFD93036),
    isDark: false,
  );

  static const List<StormPalette> all = [classicBlue, midnight, anniversary];

  /// 自定义主题的 id 前缀，导入的 JSON 主题使用 `custom:<名称>` 形式。
  static const String customPrefix = 'custom:';

  static bool isCustomId(String id) => id.startsWith(customPrefix);

  static StormPalette byId(String id) => switch (id) {
        kSkinMidnight => midnight,
        kSkinAnniversary => anniversary,
        _ => classicBlue,
      };

  /// 根据设置解析当前皮肤：若为自定义主题且 JSON 合法则使用之，否则回退到内置皮肤。
  static StormPalette fromSettings(AppSettings s) {
    if (isCustomId(s.skinId) && s.customSkinJson.isNotEmpty) {
      final custom = StormPalette.tryFromJson(s.customSkinJson);
      if (custom != null) return custom;
    }
    return byId(s.skinId);
  }

  static int _colorToInt(Color c) =>
      ((c.a * 255).round() << 24) |
      ((c.r * 255).round() << 16) |
      ((c.g * 255).round() << 8) |
      (c.b * 255).round();

  static Color _colorFrom(Object? v, Color fallback) =>
      v is num ? Color(v.toInt().clamp(0, 0xFFFFFFFF)) : fallback;

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'description': description,
        'isDark': isDark,
        'background': _colorToInt(background),
        'surface': _colorToInt(surface),
        'surfaceAlt': _colorToInt(surfaceAlt),
        'titleBar': _colorToInt(titleBar),
        'accent': _colorToInt(accent),
        'accentAlt': _colorToInt(accentAlt),
        'textPrimary': _colorToInt(textPrimary),
        'textSecondary': _colorToInt(textSecondary),
        'divider': _colorToInt(divider),
        'danger': _colorToInt(danger),
      };

  /// 从 JSON 解析自定义主题；缺字段时补齐默认色，非法内容返回 null。
  static StormPalette? tryFromJson(String raw) {
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return null;
      final m = Map<String, dynamic>.from(map);
      final isDark = m['isDark'] is bool ? m['isDark'] as bool : true;
      final fallback = isDark ? classicBlue : anniversary;
      final rawLabel = m['label'];
      final label = rawLabel is String ? rawLabel.trim() : '';
      if (label.isEmpty || label.length > 40) return null;
      final rawDesc = m['description'];
      final description = rawDesc is String && rawDesc.trim().isNotEmpty
          ? rawDesc.trim()
          : '用户导入的主题';
      return StormPalette(
        id: '$customPrefix$label',
        label: label,
        description: description,
        brightness: isDark ? Brightness.dark : Brightness.light,
        background: _colorFrom(m['background'], fallback.background),
        surface: _colorFrom(m['surface'], fallback.surface),
        surfaceAlt: _colorFrom(m['surfaceAlt'], fallback.surfaceAlt),
        titleBar: _colorFrom(m['titleBar'], fallback.titleBar),
        accent: _colorFrom(m['accent'], fallback.accent),
        accentAlt: _colorFrom(m['accentAlt'], fallback.accentAlt),
        textPrimary: _colorFrom(m['textPrimary'], fallback.textPrimary),
        textSecondary: _colorFrom(m['textSecondary'], fallback.textSecondary),
        divider: _colorFrom(m['divider'], fallback.divider),
        danger: _colorFrom(m['danger'], fallback.danger),
        isDark: isDark,
      );
    } catch (_) {
      return null;
    }
  }

  static StormPalette of(BuildContext context) =>
      Theme.of(context).extension<StormPalette>() ?? classicBlue;

  @override
  StormPalette copyWith({
    String? id,
    String? label,
    String? description,
    Brightness? brightness,
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? titleBar,
    Color? accent,
    Color? accentAlt,
    Color? textPrimary,
    Color? textSecondary,
    Color? divider,
    Color? danger,
    bool? isDark,
  }) {
    return StormPalette(
      id: id ?? this.id,
      label: label ?? this.label,
      description: description ?? this.description,
      brightness: brightness ?? this.brightness,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      titleBar: titleBar ?? this.titleBar,
      accent: accent ?? this.accent,
      accentAlt: accentAlt ?? this.accentAlt,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      divider: divider ?? this.divider,
      danger: danger ?? this.danger,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  StormPalette lerp(ThemeExtension<StormPalette>? other, double t) {
    if (other is! StormPalette) return this;
    return StormPalette(
      id: t < 0.5 ? id : other.id,
      label: t < 0.5 ? label : other.label,
      description: t < 0.5 ? description : other.description,
      brightness: t < 0.5 ? brightness : other.brightness,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      titleBar: Color.lerp(titleBar, other.titleBar, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentAlt: Color.lerp(accentAlt, other.accentAlt, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

/// 根据皮肤构建全局 [ThemeData]。
ThemeData buildStormTheme(StormPalette p) {
  final scheme = ColorScheme(
    brightness: p.brightness,
    primary: p.accent,
    onPrimary: Colors.white,
    secondary: p.accentAlt,
    onSecondary: Colors.white,
    error: p.danger,
    onError: Colors.white,
    surface: p.surface,
    onSurface: p.textPrimary,
    surfaceContainerHighest: p.surfaceAlt,
    onSurfaceVariant: p.textSecondary,
    outline: p.divider,
    outlineVariant: p.divider,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.background,
    canvasColor: p.surface,
    dividerColor: p.divider,
    splashFactory: InkSparkle.splashFactory,
    extensions: [p],
    appBarTheme: AppBarTheme(
      backgroundColor: p.titleBar,
      foregroundColor: p.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.divider),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      modalBackgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.isDark ? const Color(0xF0222630) : const Color(0xF214202E),
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 3,
      activeTrackColor: p.accent,
      inactiveTrackColor: p.isDark ? Colors.white24 : const Color(0x33445566),
      thumbColor: p.accent,
      overlayColor: p.accent.withValues(alpha: 0.18),
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? Colors.white : null,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? p.accent : null,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.accent.withValues(alpha: 0.22),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: 11, color: p.textSecondary),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? p.accent
              : p.textSecondary,
        ),
      ),
    ),
    textTheme: Typography.material2021(platform: TargetPlatform.android)
        .white
        .apply(
          bodyColor: p.textPrimary,
          displayColor: p.textPrimary,
        ),
  );
}