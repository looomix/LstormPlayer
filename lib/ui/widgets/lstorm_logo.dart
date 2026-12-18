// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

/// LstormPlayer 品牌标识（来自 `assets/` 下的原创设计稿）。
///
/// - 默认显示「徽章 + 字标」完整版，用于首页与关于页；
/// - `iconOnly: true` 时仅显示徽章图形，用于标题栏、迷你模式等小尺寸场景。
class LstormLogo extends StatelessWidget {
  const LstormLogo({super.key, this.size = 64, this.iconOnly = false});

  final double size;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        iconOnly ? 'assets/logo_icon.png' : 'assets/logo.png',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        semanticLabel: 'LstormPlayer',
      ),
    );
  }
}
