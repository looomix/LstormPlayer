import 'package:flutter/widgets.dart';

/// 全局设计常量：间距、圆角与字号层级，避免各页面硬编码不一致。
class StormSpacing {
  const StormSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  static const EdgeInsets page = EdgeInsets.fromLTRB(24, 22, 24, 32);
  static const EdgeInsets pageNarrow = EdgeInsets.fromLTRB(14, 16, 14, 28);
  static const EdgeInsets card = EdgeInsets.all(16);
}

class StormRadius {
  const StormRadius._();

  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double pill = 28;

  static const BorderRadius smAll = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdAll = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgAll = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius xlAll = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius pillAll = BorderRadius.all(Radius.circular(pill));
}

class StormType {
  const StormType._();

  static const double caption = 11;
  static const double small = 12;
  static const double body = 13;
  static const double label = 14;
  static const double subtitle = 15;
  static const double title = 18;
  static const double pageTitle = 22;
  static const double hero = 30;
}

/// 最小可点击热区（Material 可访问性建议 48dp）。
const double kMinTouchTarget = 48;

const Size kMinTouchSize = Size(kMinTouchTarget, kMinTouchTarget);
