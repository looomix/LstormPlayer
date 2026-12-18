// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lstormplayer/core/models.dart';
import 'package:lstormplayer/core/theme.dart';
import 'package:lstormplayer/ui/widgets/lstorm_logo.dart';

void main() {
  testWidgets('LstormLogo 在各尺寸下可渲染且不溢出', (tester) async {
    for (final size in <double>[24, 64, 160]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: LstormLogo(size: size)),
          ),
        ),
      );
      expect(find.byType(LstormLogo), findsOneWidget);
      final box = tester.renderObject<RenderBox>(find.byType(LstormLogo));
      expect(box.size.width, size);
      expect(box.size.height, size);
      await tester.pump();
    }
  });

  testWidgets('全部内置皮肤均可构建 ThemeData 且调色板有效', (tester) async {
    for (final id in kSkinIds) {
      final palette = StormPalette.fromSettings(
        AppSettings(skinId: id),
      );
      final theme = buildStormTheme(palette);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Text('skin=$id', style: TextStyle(color: palette.textPrimary)),
          ),
        ),
      );
      expect(find.textContaining('skin='), findsOneWidget);
      expect(theme.extension<StormPalette>(), isNotNull);
      await tester.pump();
    }
  });
}
