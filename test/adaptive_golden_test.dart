// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lstormplayer/core/l10n/l10n.dart';
import 'package:lstormplayer/core/models.dart';
import 'package:lstormplayer/core/player_controller.dart';
import 'package:lstormplayer/core/storage.dart';
import 'package:lstormplayer/core/theme.dart';
import 'package:lstormplayer/ui/tabs/library_tab.dart';
import 'package:lstormplayer/ui/tabs/player_home_tab.dart';
import 'package:lstormplayer/ui/tabs/settings_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 测试用轻量控制器：只实现三个标签页构建时读取的状态，避免在单测中启动 libmpv。
class _FakeController extends ChangeNotifier implements PlayerController {
  _FakeController(this._settings);

  AppSettings _settings;

  @override
  AppSettings get settings => _settings;

  @override
  final ValueNotifier<int> appearanceRevision = ValueNotifier<int>(0);

  @override
  bool get hasMedia => false;

  @override
  String get latestResumePath => '';

  @override
  ResumeEntry? resumeFor(String path) => null;

  @override
  List<String> get recentPaths => const <String>[];

  @override
  List<String> get libraryFolders => const <String>[];

  @override
  Set<String> get favorites => const <String>{};

  @override
  bool isFavorite(String path) => false;

  @override
  int get totalStatCount => 0;

  @override
  int get totalPlayCount => 0;

  @override
  int get totalWatchedMs => 0;

  @override
  Future<void> updateSettings(AppSettings next) async {
    _settings = next;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app({
  required Widget child,
  required StormPalette palette,
  String lang = 'zh',
  Size size = const Size(430, 820),
  double textScale = 1.0,
}) {
  setL10nLang(lang);
  return SizedBox(
    width: size.width,
    height: size.height,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: localeForLanguage(lang),
      supportedLocales: [for (final code in kLanguageList) Locale(code)],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildStormTheme(palette),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          size: size,
        ),
        child: Directionality(
          textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('关键页面 golden 快照', () {
    testWidgets('8 套皮肤设置页快照', (tester) async {
      tester.view.physicalSize = const Size(520, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      for (final palette in StormPalette.all) {
        final c = _FakeController(AppSettings(skinId: palette.id));
        await tester.pumpWidget(
          Center(
            child: RepaintBoundary(
              key: const ValueKey('golden'),
              child: _app(
                palette: palette,
                child: SettingsTab(controller: c),
                size: const Size(430, 820),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'skin=${palette.id}');
        await expectLater(
          find.byKey(const ValueKey('golden')),
          matchesGoldenFile('goldens/settings_${palette.id}.png'),
        );
      }
    });

    testWidgets('10 种语言设置页快照', (tester) async {
      tester.view.physicalSize = const Size(520, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      for (final lang in kLanguageList) {
        final c = _FakeController(AppSettings(language: lang));
        await tester.pumpWidget(
          Center(
            child: RepaintBoundary(
              key: const ValueKey('golden'),
              child: _app(
                palette: StormPalette.classicBlue,
                lang: lang,
                child: SettingsTab(controller: c),
                size: const Size(430, 820),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'lang=$lang');
        await expectLater(
          find.byKey(const ValueKey('golden')),
          matchesGoldenFile(
              'goldens/settings_lang_${lang.replaceAll('-', '_')}.png'),
        );
      }
    });
  });

  group('大字体与 320dp 窄屏回归', () {
    testWidgets('首页 / 媒体库 / 设置页在 320dp + 2.0 倍字体下无溢出', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      for (final lang in const ['zh', 'de', 'ru', 'ar']) {
        final c = _FakeController(const AppSettings());
        final pages = <Widget>[
          PlayerHomeTab(controller: c, onOpenPlayer: () {}),
          LibraryTab(controller: c, onOpenPlayer: () {}),
          SettingsTab(controller: c),
        ];
        for (final page in pages) {
          await tester.pumpWidget(
            _app(
              palette: StormPalette.porcelain,
              lang: lang,
              size: const Size(320, 640),
              textScale: 2.0,
              child: page,
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull,
              reason: '${page.runtimeType} lang=$lang top');
          // 分页滚动，确保下方卡片同样参与布局且无溢出。
          for (var i = 0; i < 3; i++) {
            await tester.drag(
                find.byType(Scrollable).first, const Offset(0, -420));
            await tester.pump();
            expect(tester.takeException(), isNull,
                reason: '${page.runtimeType} lang=$lang scroll $i');
          }
        }
      }
    });

    testWidgets('设置页选择项改用下拉且可切换硬件解码', (tester) async {
      final c = _FakeController(const AppSettings());
      await tester.pumpWidget(
        _app(
          palette: StormPalette.classicBlue,
          child: SettingsTab(controller: c),
        ),
      );
      await tester.pump();
      expect(find.byType(ChoiceChip), findsNothing);
      final list = find.byType(Scrollable).first;
      await tester.ensureVisible(find.text('自动（推荐）'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('自动（推荐）'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('仅软解').last);
      await tester.pumpAndSettle();
      expect(c.settings.hardwareDecode, 'no');
      await tester.scrollUntilVisible(
        find.text('自动探测'),
        300,
        scrollable: list,
      );
      expect(find.text('自动探测'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('RTL（阿拉伯语）下应用方向为从右到左', (tester) async {
      setL10nLang('ar');
      expect(isCurrentLtr, isFalse);
      setL10nLang('zh');
      expect(isCurrentLtr, isTrue);
      final c = _FakeController(const AppSettings(language: 'ar'));
      await tester.pumpWidget(
        _app(
          palette: StormPalette.classicBlue,
          lang: 'ar',
          child: SettingsTab(controller: c),
        ),
      );
      expect(tester.takeException(), isNull);
      final dir = Directionality.of(tester.element(find.byType(SettingsTab)));
      expect(dir, TextDirection.rtl);
    });
  });

  test('语言切换后持久化并在重新加载后保持', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await AppStorage.load();
    await storage.writeSettings(
      const AppSettings(language: 'de', skinId: kSkinSakura),
    );
    await storage.flush();
    final reloaded = AppStorage(await SharedPreferences.getInstance());
    expect(reloaded.readSettings().language, 'de');
    expect(reloaded.readSettings().skinId, kSkinSakura);
    setL10nLang('de');
    expect(tr('设置'), isNot('设置'));
    setL10nLang('zh');
    storage.dispose();
  });
}
