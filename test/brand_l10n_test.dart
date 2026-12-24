// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lstormplayer/core/legal.dart';
import 'package:lstormplayer/core/l10n/l10n.dart';
import 'package:lstormplayer/core/models.dart';
import 'package:lstormplayer/core/theme.dart';
import 'package:lstormplayer/ui/widgets/lstorm_logo.dart';

void main() {
  group('品牌与合规', () {
    test('应用名、联系方式与发布链接', () {
      expect(kAppName, 'LstormPlayer');
      expect(kAppVersion, '2.3.0');
      expect(kAppEmail, 'wu011111@gmail.com');
      expect(kAppReleasesUrl, 'https://github.com/looomix/LstormPlayer/releases');
      expect(kAppRepoUrl, 'https://github.com/looomix/LstormPlayer');
    });

    test('免责声明为双语、提及联系方式且不含第三方品牌描述', () {
      expect(kDisclaimerZh, contains(kAppEmail));
      expect(kDisclaimerEn, contains(kAppEmail));
      expect(kDisclaimerZh, contains('LstormPlayer'));
      expect(kDisclaimerEn, contains('LstormPlayer'));
      for (final forbidden in const ['暴风', 'Baofeng', 'StormPlayer']) {
        expect(kDisclaimerZh.contains(forbidden), isFalse, reason: forbidden);
        expect(kDisclaimerEn.contains(forbidden), isFalse, reason: forbidden);
      }
    });
  });

  group('内置皮肤', () {
    test('提供 8 套以上不重复皮肤且 id/名称唯一', () {
      expect(StormPalette.all.length, greaterThanOrEqualTo(8));
      expect(StormPalette.all.map((p) => p.id).toSet().length,
          StormPalette.all.length);
      expect(StormPalette.all.map((p) => p.label).toSet().length,
          StormPalette.all.length);
      expect(kSkinIds, containsAll(StormPalette.all.map((p) => p.id)));
      final labels = StormPalette.all.map((p) => p.label).join('|');
      expect(labels.contains('十周年'), isFalse);
      expect(labels.contains('银'), isFalse);
    });
  });

  group('多语言', () {
    test('支持 10 种语言并包含繁体中文、韩语、日语、俄语、德语、法语、西班牙语、阿拉伯语', () {
      expect(kLanguageList.length, greaterThanOrEqualTo(10));
      expect(
        kLanguages,
        containsAll(const ['zh', 'zh-Hant', 'en', 'ko', 'ja', 'ru', 'de', 'fr', 'es', 'ar']),
      );
      expect(kLanguageNativeNames.keys.toSet(), containsAll(kLanguages));
    });

    test('切换语言后 tr / trArgs 生效并支持回退与 RTL', () {
      addTearDown(() => setL10nLang('zh'));
      setL10nLang('zh');
      expect(tr('设置'), '设置');
      setL10nLang('en');
      expect(tr('设置'), 'Settings');
      expect(trArgs('已添加 {0} 个文件到播放列表', [3]), 'Added 3 file(s) to playlist');
      expect(isCurrentLtr, isTrue);
      setL10nLang('ar');
      expect(tr('设置'), isNot('设置'));
      expect(isCurrentLtr, isFalse);
      expect(
        trArgs('已添加 {0} 个文件到播放列表', ['{1}']),
        isNot(contains('{0}')),
      );
      setL10nLang('zh');
      expect(trArgs('已添加 {0} 个文件到播放列表', ['{1}']), '已添加 {1} 个文件到播放列表');
      setL10nLang('unknown');
      expect(tr('设置'), '设置');
    });

    test('所有语言翻译覆盖全部键且占位符与中文键一致', () {
      final zh = l10nTableFor('en')!;
      final placeholder = RegExp(r'\{\d+\}');
      for (final code in kLanguageList) {
        if (code == 'zh') continue;
        final table = l10nTableFor(code)!;
        expect(table.length, zh.length, reason: code);
        // 以英文表键集合为基准：每个键在其余语言表中均存在且非空。
        for (final entry in zh.entries) {
          final value = table[entry.key];
          expect(value, isNotNull, reason: '$code missing: ${entry.key}');
          expect(value!.trim().isNotEmpty, isTrue, reason: '$code empty: ${entry.key}');
          final want =
              placeholder.allMatches(entry.key).map((m) => m[0]).toSet();
          final got = placeholder.allMatches(value).map((m) => m[0]).toSet();
          expect(got.containsAll(want), isTrue,
              reason: '$code placeholder: ${entry.key}');
        }
      }
    });

    test('语言设置持久化往返', () {
      for (final code in kLanguageList) {
        final s = AppSettings(language: code);
        final back = AppSettings.fromJson(jsonDecode(jsonEncode(s.toJson())));
        expect(back.language, code);
      }
    });
  });

  group('LOGO', () {
    testWidgets('LstormLogo 完整版与图标版均可渲染', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: Center(child: LstormLogo(size: 96))),
      ));
      expect(find.byType(LstormLogo), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: Center(child: LstormLogo(size: 48, iconOnly: true))),
      ));
      expect(tester.takeException(), isNull);
    });
  });
}
