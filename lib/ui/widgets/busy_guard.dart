import 'package:flutter/widgets.dart';

/// 防重复触发：异步按钮在执行中忽略再次点击，并在界面上暴露 busy 状态。
mixin BusyGuard<T extends StatefulWidget> on State<T> {
  final Set<String> _busyKeys = <String>{};

  bool isBusy(String key) => _busyKeys.contains(key);

  Future<void> runGuarded(String key, Future<void> Function() action) async {
    if (_busyKeys.contains(key) || !mounted) return;
    setState(() => _busyKeys.add(key));
    try {
      await action();
    } catch (_) {
      // 具体错误提示由 action 自行处理，这里只保证 busy 状态被释放。
    } finally {
      if (mounted) setState(() => _busyKeys.remove(key));
    }
  }
}
