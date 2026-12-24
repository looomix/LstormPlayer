import 'package:flutter/widgets.dart';

/// 只有在 [active] 为 true 时才响应 [listenable] 通知并重建的构建器。
///
/// 用于 IndexedStack 常驻页签：隐藏页签仍保留滚动位置等 State，
/// 但不再因控制器的高频通知（滑块拖动、歌词换行等）做无意义重建。
class ActiveListenableBuilder extends StatefulWidget {
  const ActiveListenableBuilder({
    super.key,
    required this.listenable,
    required this.active,
    required this.builder,
  });

  final Listenable listenable;
  final bool active;
  final WidgetBuilder builder;

  @override
  State<ActiveListenableBuilder> createState() =>
      _ActiveListenableBuilderState();
}

class _ActiveListenableBuilderState extends State<ActiveListenableBuilder> {
  @override
  void initState() {
    super.initState();
    if (widget.active) widget.listenable.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant ActiveListenableBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listenable != widget.listenable) {
      if (oldWidget.active) oldWidget.listenable.removeListener(_onChanged);
      if (widget.active) widget.listenable.addListener(_onChanged);
    } else if (oldWidget.active != widget.active) {
      if (widget.active) {
        widget.listenable.addListener(_onChanged);
      } else {
        widget.listenable.removeListener(_onChanged);
      }
    }
  }

  @override
  void dispose() {
    if (widget.active) widget.listenable.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    // 不可见时不重建；切回可见时父级（页签切换）会触发一次重建，届时读取最新状态。
    if (!widget.active) return;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}