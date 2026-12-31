// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';

import 'models.dart';

/// 内置皮肤：深色与浅色并存，覆盖不同审美与使用场景。
/// 名称与描述使用中文作为文案键，由 `l10n.dart` 按当前界面语言翻译。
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

  /// 卡片投影令牌（浅色更轻，深色不额外加阴影）。
  Color get cardShadow =>
      isDark ? const Color(0x00000000) : const Color(0x0F14202E);

  static const StormPalette classicBlue = StormPalette(
    id: kSkinClassicBlue,
    label: '晴空蓝',
    description: '浅蓝晴空 + 冰爽流光，通透轻盈',
    brightness: Brightness.light,
    background: Color(0xFFEAF4FF),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFDDEEFF),
    titleBar: Color(0xFFF4F9FF),
    accent: Color(0xFF0F6FC6),
    accentAlt: Color(0xFF2A9BE8),
    textPrimary: Color(0xFF12263A),
    textSecondary: Color(0xFF526B82),
    divider: Color(0xFFC7DDF2),
    danger: Color(0xFFD93036),
    isDark: false,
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

  static const StormPalette porcelain = StormPalette(
    id: kSkinPorcelain,
    label: '晨雾白',
    description: '柔和浅色，日间使用清爽护眼',
    brightness: Brightness.light,
    background: Color(0xFFEDF2F8),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFE3EBF5),
    titleBar: Color(0xFFF6F9FD),
    accent: Color(0xFF0761C4),
    accentAlt: Color(0xFF0F8FD6),
    textPrimary: Color(0xFF14202E),
    textSecondary: Color(0xFF4B5C70),
    divider: Color(0xFFC8D5E4),
    danger: Color(0xFFD93036),
    isDark: false,
  );

  static const StormPalette aurora = StormPalette(
    id: kSkinAurora,
    label: '极光紫',
    description: '深邃紫夜与霓虹青，梦幻科技感',
    brightness: Brightness.dark,
    background: Color(0xFF0E0B1F),
    surface: Color(0xFF171331),
    surfaceAlt: Color(0xFF221B45),
    titleBar: Color(0xFF120E28),
    accent: Color(0xFFA78BFA),
    accentAlt: Color(0xFF22D3EE),
    textPrimary: Color(0xFFF3F0FF),
    textSecondary: Color(0xFFA59FC7),
    divider: Color(0xFF2A2255),
    danger: Color(0xFFFF5C7A),
    isDark: true,
  );

  static const StormPalette emerald = StormPalette(
    id: kSkinEmerald,
    label: '森野绿',
    description: '墨绿林影配青柠光束，沉静自然',
    brightness: Brightness.dark,
    background: Color(0xFF07130F),
    surface: Color(0xFF0E1F19),
    surfaceAlt: Color(0xFF163028),
    titleBar: Color(0xFF0A1914),
    accent: Color(0xFF34D399),
    accentAlt: Color(0xFFA3E635),
    textPrimary: Color(0xFFEFFBF7),
    textSecondary: Color(0xFF8FB3A6),
    divider: Color(0xFF1D3B31),
    danger: Color(0xFFFF6B6B),
    isDark: true,
  );

  static const StormPalette sunset = StormPalette(
    id: kSkinSunset,
    label: '暮光橙',
    description: '暖棕底色与落日金橙，温润复古',
    brightness: Brightness.dark,
    background: Color(0xFF190D08),
    surface: Color(0xFF26140D),
    surfaceAlt: Color(0xFF342016),
    titleBar: Color(0xFF1F100A),
    accent: Color(0xFFFF8A3D),
    accentAlt: Color(0xFFFFC857),
    textPrimary: Color(0xFFFFF4EC),
    textSecondary: Color(0xFFC4A494),
    divider: Color(0xFF3D281C),
    danger: Color(0xFFFF5C63),
    isDark: true,
  );

  static const StormPalette sakura = StormPalette(
    id: kSkinSakura,
    label: '樱霞粉',
    description: '轻盈粉白与莓果色，温柔明快',
    brightness: Brightness.light,
    background: Color(0xFFFFF3F6),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFFFE3EC),
    titleBar: Color(0xFFFFF8FA),
    accent: Color(0xFFC92B6E),
    accentAlt: Color(0xFFF06BA0),
    textPrimary: Color(0xFF3A1826),
    textSecondary: Color(0xFF7A5564),
    divider: Color(0xFFEBC3D1),
    danger: Color(0xFFD9304F),
    isDark: false,
  );

  static const StormPalette ocean = StormPalette(
    id: kSkinOcean,
    label: '碧海青',
    description: '深海青蓝配薄荷光，清凉通透',
    brightness: Brightness.dark,
    background: Color(0xFF05161B),
    surface: Color(0xFF0A242B),
    surfaceAlt: Color(0xFF10343D),
    titleBar: Color(0xFF071C22),
    accent: Color(0xFF14C8C8),
    accentAlt: Color(0xFF5EEAD4),
    textPrimary: Color(0xFFEDFCFC),
    textSecondary: Color(0xFF88AFB5),
    divider: Color(0xFF18414A),
    danger: Color(0xFFFF5C63),
    isDark: true,
  );

  static const List<StormPalette> all = [
    classicBlue,
    midnight,
    porcelain,
    aurora,
    emerald,
    sunset,
    sakura,
    ocean,
  ];

  /// 自定义主题的 id 前缀，导入的 JSON 主题使用 `custom:<名称>` 形式。
  static const String customPrefix = kCustomSkinPrefix;

  static bool isCustomId(String id) => id.startsWith(customPrefix);

  static StormPalette byId(String id) => switch (id) {
        kSkinMidnight => midnight,
        kSkinPorcelain => porcelain,
        // 兼容旧版本保存的皮肤 id。
        'anniversary' => porcelain,
        kSkinAurora => aurora,
        kSkinEmerald => emerald,
        kSkinSunset => sunset,
        kSkinSakura => sakura,
        kSkinOcean => ocean,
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
      final fallback = isDark ? classicBlue : porcelain;
      final rawLabel = m['label'];
      final label = rawLabel is String ? rawLabel.trim() : '';
      if (label.isEmpty || label.length > 40) return null;
      final rawDesc = m['description'];
      final desc = rawDesc is String ? rawDesc.trim() : '';
      final description = desc.isEmpty
          ? '用户导入的主题'
          : (desc.length > 120 ? desc.substring(0, 120) : desc);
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

final Map<String, ThemeData> _stormThemeCache = <String, ThemeData>{};

/// 根据皮肤构建全局 [ThemeData]（带缓存：同一皮肤只在首次或变更时构建，避免每帧重建）。
ThemeData buildStormTheme(StormPalette p) {
  final key = jsonEncode(p.toJson());
  final cached = _stormThemeCache[key];
  if (cached != null) return cached;
  final theme = _buildStormThemeUncached(p);
  if (_stormThemeCache.length >= 16) {
    _stormThemeCache.remove(_stormThemeCache.keys.first);
  }
  _stormThemeCache[key] = theme;
  return theme;
}

ThemeData _buildStormThemeUncached(StormPalette p) {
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
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    extensions: [p],
    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(48, 48)),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
    ),
    filledButtonTheme: const FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(48, 48)),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
    ),
    outlinedButtonTheme: const OutlinedButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(48, 48)),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
    ),
    textButtonTheme: const TextButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(48, 48)),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
    ),
    listTileTheme: ListTileThemeData(
      textColor: p.textPrimary,
      iconColor: p.textSecondary,
      titleTextStyle: TextStyle(
        color: p.textPrimary,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      subtitleTextStyle: TextStyle(
        color: p.textSecondary,
        fontSize: 12,
        height: 1.35,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.divider),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.accent, width: 1.6),
      ),
      hintStyle: TextStyle(color: p.textSecondary, fontSize: 13),
    ),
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