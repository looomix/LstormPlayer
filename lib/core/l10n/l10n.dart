/// 轻量级界面多语言支持。
///
/// 以中文原文作为文案键（`tr('设置')`），当前语言由 [setL10nLang] 在应用
/// 根据设置重建时同步更新；未翻译的条目自动回退到英文，再回退到中文原文。
/// 带变量的文案使用 `{0}` / `{1}` 占位符，通过 [trArgs] 填充。
library;

import 'dart:ui' show Locale;

import 'ar.dart';
import 'de.dart';
import 'en.dart';
import 'es.dart';
import 'fr.dart';
import 'ja.dart';
import 'ko.dart';
import 'ru.dart';
import 'zh_hant.dart';

/// 供界面语言选择器展示的原生名称（键为语言代码）。
const Map<String, String> kLanguageNativeNames = {
  'zh': '简体中文',
  'zh-Hant': '繁體中文',
  'en': 'English',
  'ko': '한국어',
  'ja': '日本語',
  'ru': 'Русский',
  'de': 'Deutsch',
  'fr': 'Français',
  'es': 'Español',
  'ar': 'العربية',
};

/// 把应用语言代码映射为标准 [Locale]（`zh-Hant` 需要按 script 子标签解析，
/// 直接 `Locale('zh-Hant')` 会被误当成地区代码，导致繁中系统控件回退失败）。
Locale localeForLanguage(String code) {
  if (code == 'zh-Hant') {
    return const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
  }
  return Locale(code);
}

String _current = 'zh';

String get currentL10nLang => _current;

/// 当前语言是否为从右向左（RTL）书写。
bool get isCurrentLtr => _current != 'ar';

void setL10nLang(String code) {
  _current = kLanguageNativeNames.containsKey(code) ? code : 'zh';
}

final Map<String, Map<String, String>> _tables = {
  'zh-Hant': kZhHant,
  'en': kEn,
  'ko': kKo,
  'ja': kJa,
  'ru': kRu,
  'de': kDe,
  'fr': kFr,
  'es': kEs,
  'ar': kAr,
};

/// 返回指定语言的内置翻译表（仅用于测试与校验覆盖率）。
Map<String, String>? l10nTableFor(String code) => _tables[code];

/// 翻译一条中文文案键。
String tr(String zh) {
  if (_current == 'zh') return zh;
  final direct = _tables[_current]?[zh];
  if (direct != null) return direct;
  return kEn[zh] ?? zh;
}

/// 翻译带 `{0}`、`{1}` 占位符的文案并填充参数。
String trArgs(String zh, List<Object?> args) {
  // 单次正则替换，避免参数内容本身包含 `{1}` 等占位符时被二次替换。
  return tr(zh).replaceAllMapped(RegExp(r'\{(\d+)\}'), (m) {
    final idx = int.tryParse(m.group(1) ?? '');
    if (idx == null || idx < 0 || idx >= args.length) return m.group(0)!;
    return '${args[idx]}';
  });
}
