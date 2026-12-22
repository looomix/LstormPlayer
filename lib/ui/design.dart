import 'package:flutter/widgets.dart';

/// 全局间距令牌（当前界面已实际采用的尺寸）。
class StormSpacing {
  const StormSpacing._();

  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  static const EdgeInsetsGeometry page = EdgeInsetsDirectional.fromSTEB(24, 22, 24, 32);
  static const EdgeInsetsGeometry pageNarrow =
      EdgeInsetsDirectional.fromSTEB(14, 16, 14, 28);
}

/// 全局圆角令牌（当前界面已实际采用的尺寸）。
class StormRadius {
  const StormRadius._();

  static const double lg = 16;
  static const double pill = 28;
}

/// 全局字号令牌（当前界面已实际采用的层级）。
class StormType {
  const StormType._();

  static const double body = 13;
  static const double subtitle = 15;
}

/// 最小可点击热区（Material 可访问性建议 48dp）。
const double kMinTouchTarget = 48;
