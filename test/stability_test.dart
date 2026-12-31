// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lstormplayer/core/media_scanner.dart';
import 'package:lstormplayer/core/playback_service.dart';
import 'package:lstormplayer/core/models.dart';
import 'package:lstormplayer/core/storage.dart';
import 'package:lstormplayer/core/theme.dart';
import 'package:lstormplayer/core/window_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final l1 = lum(a);
  final l2 = lum(b);
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('存储稳定性', () {
    test('高频写入去抖、读己之写，flush 后真正落盘', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await AppStorage.load();
      await storage.writeSettings(const AppSettings(volume: 10));
      await storage.writeSettings(const AppSettings(volume: 80));
      expect(storage.hasPendingWrites, isTrue);
      expect(storage.readSettings().volume, 80);
      await storage.flush();
      expect(storage.hasPendingWrites, isFalse);

      final prefs = await SharedPreferences.getInstance();
      final reloaded = AppStorage(prefs);
      expect(reloaded.readSettings().volume, 80);
      storage.dispose();
    });

    test('损坏 JSON 会备份原文并回退默认值', () async {
      SharedPreferences.setMockInitialValues({
        'sp.settings.v1': '{not-json',
        'sp.playlist.v1': '{also-bad',
      });
      final storage = await AppStorage.load();
      expect(storage.readSettings().skinId, kSkinClassicBlue);
      expect(storage.readPlaylist(), isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('sp.corrupt.sp.settings.v1'), '{not-json');
      expect(prefs.getString('sp.corrupt.sp.playlist.v1'), '{also-bad');
    });

    test('字段类型错误的旧数据被逐条跳过，不影响其它有效记录', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      SharedPreferences.setMockInitialValues({
        'sp.resume.v1': jsonEncode({
          '/good.mp4': {'p': 12000, 'd': 60000, 't': now},
          '/bad.mp4': {'p': 'not-a-number', 'd': null, 't': []},
          '/zero.mp4': 'oops',
        }),
        'sp.stats.v1': jsonEncode({
          '/good.mp4': {'c': 'broken', 'w': 5000, 't': now},
        }),
        'sp.settings.v1': jsonEncode({
          'volume': 'loud',
          'rate': 99,
          'language': 'xx',
          'skinId': 'missing-skin',
        }),
      });
      final storage = await AppStorage.load();
      expect(storage.readResume().containsKey('/good.mp4'), isTrue);
      expect(storage.readResume().containsKey('/bad.mp4'), isFalse);
      expect(storage.readStats()['/good.mp4']?.watchedMs, 5000);
      final s = storage.readSettings();
      expect(s.volume, 100);
      expect(s.rate, 4.0);
      expect(s.language, 'zh');
      expect(s.skinId, kSkinClassicBlue);
    });
  });

  group('主题与可读性', () {
    test('ThemeData 构建带缓存，同一皮肤复用同一实例', () {
      final a = buildStormTheme(StormPalette.classicBlue);
      final b = buildStormTheme(StormPalette.classicBlue);
      expect(identical(a, b), isTrue);
      final c = buildStormTheme(StormPalette.porcelain);
      expect(identical(a, c), isFalse);
    });

    test('全部 8 套皮肤正文 / 次要文字 / 强调色达到 WCAG 可读对比度', () {
      for (final p in StormPalette.all) {
        expect(_contrast(p.textPrimary, p.surface), greaterThanOrEqualTo(7.0),
            reason: '${p.id} primary');
        expect(_contrast(p.textSecondary, p.surface), greaterThanOrEqualTo(4.5),
            reason: '${p.id} secondary/surface');
        expect(
            _contrast(p.textSecondary, p.background), greaterThanOrEqualTo(4.5),
            reason: '${p.id} secondary/background');
        expect(_contrast(p.accent, p.surface), greaterThanOrEqualTo(4.5),
            reason: '${p.id} accent');
      }
    });

    test('浅色皮肤投影令牌与深色区分', () {
      expect(StormPalette.classicBlue.cardShadow.a, greaterThan(0));
      expect(StormPalette.porcelain.cardShadow.a, greaterThan(0));
      expect(StormPalette.midnight.cardShadow.a, 0);
    });

    test('默认晴空蓝皮肤为浅蓝浅色主题并保持品牌色一致', () {
      const p = StormPalette.classicBlue;
      expect(p.label, '晴空蓝');
      expect(p.isDark, isFalse);
      expect(p.brightness, Brightness.light);
      expect(p.accent, const Color(0xFF0F6FC6));
      expect(p.accentAlt, const Color(0xFF2A9BE8));
      expect(p.background, const Color(0xFFEAF4FF));
    });
  });

  group('诊断与媒体排序', () {
    test('诊断文本包含版本 / 关键设置且不含账号隐私字段', () {
      final text = buildDiagnostics(
        settings: const AppSettings(
          hardwareDecode: 'no',
          subtitleEncoding: 'utf-8',
          rate: 1.5,
        ),
        appVersion: '2.3.3',
        engine: 'libmpv test',
        mediaCount: 3,
        resumeCount: 2,
        favoriteCount: 1,
        libraryFolderCount: 4,
        bookmarkCount: 5,
        currentMedia: '/tmp/movie.mp4',
        currentError: null,
      );
      expect(text, contains('LstormPlayer 诊断信息'));
      expect(text, contains('版本: 2.3.3'));
      expect(text, contains('硬件解码: no'));
      expect(text, contains('播放列表条数: 3'));
      expect(text, contains('不含任何账号、网络或个人信息'));
    });

    test('媒体过滤忽略大小写并支持名称 / 路径排序', () {
      final list = filterAndSortMedia(
        ['/b/Video.MP4', '/a/song.flac', '/c/clip.mp4'],
        query: 'video',
        sortBy: 'path',
      );
      expect(list, ['/b/Video.MP4']);
      final byName = filterAndSortMedia(
        ['/z/a.mp4', '/a/z.mp4'],
        sortBy: 'name',
      );
      expect(byName.first, '/z/a.mp4');
    });
  });

  group('窗口越界与扫描取消', () {
    test('保存的窗口落在副屏外时夹回主显示器可见区域', () {
      final r = WindowService.clampBoundsToRect(
        const WindowBounds(x: 3500, y: -800, width: 1500, height: 900),
        const Rect.fromLTWH(0, 48, 1920, 1032),
      );
      expect(r.width, 1500);
      expect(r.x, lessThanOrEqualTo(1920 - 1500));
      expect(r.x, greaterThanOrEqualTo(0));
      expect(r.y, greaterThanOrEqualTo(48));
      expect(r.y, lessThanOrEqualTo(48 + 1032 - 48));
    });

    test('超大窗口夹进可用区域且保留 maximized 标记', () {
      final r = WindowService.clampBoundsToRect(
        const WindowBounds(
            x: 0, y: 0, width: 5000, height: 4000, maximized: true),
        const Rect.fromLTWH(0, 0, 1280, 720),
      );
      expect(r.width, 1280);
      expect(r.height, 720);
      expect(r.maximized, isTrue);
    });

    test('后台扫描支持取消且正常扫描返回媒体文件', () async {
      final dir = await Directory.systemTemp.createTemp('lstorm_scan_');
      try {
        final f = File('${dir.path}/movie.mp4');
        await f.writeAsString('x');
        await File('${dir.path}/note.txt').writeAsString('no');

        final normal = await startMediaFolderScan(dir.path).future;
        expect(normal, contains(f.path));
        expect(normal.any((p) => p.endsWith('.txt')), isFalse);

        final task = startMediaFolderScan(dir.path);
        task.cancel();
        expect(task.isCancelled, isTrue);
        expect(await task.future, isEmpty);
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });
}
