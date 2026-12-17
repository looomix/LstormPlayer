// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

/// StormPlayer 原创 LOGO：电光蓝渐变圆角方块 + 半开「风暴之眼」圆环 + 播放三角。
///
/// 与 assets/logo.png 为同一套视觉，矢量绘制保证任意尺寸清晰。
class StormLogo extends StatelessWidget {
  const StormLogo({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: const _StormLogoPainter(),
    );
  }
}

class _StormLogoPainter extends CustomPainter {
  const _StormLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.225));
    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF22D3EE), Color(0xFF1D4ED8)],
      ).createShader(rect);
    canvas.drawRRect(rrect, bg);

    // 半开圆环：起点 -55°，扫过 250°。
    final ringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.96)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.051
      ..strokeCap = StrokeCap.round;
    final ringRect = Rect.fromCircle(
      center: Offset(s * 0.5, s * 0.5),
      radius: s * 0.275,
    );
    canvas.drawArc(ringRect, -0.9599, 4.3633, false, ringPaint);

    // 播放三角。
    final tri = Path()
      ..moveTo(s * 0.42, s * 0.322)
      ..lineTo(s * 0.42, s * 0.678)
      ..lineTo(s * 0.703, s * 0.5)
      ..close();
    canvas.drawPath(tri, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _StormLogoPainter oldDelegate) => false;
}