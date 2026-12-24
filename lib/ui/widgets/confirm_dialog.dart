// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';

/// 通用二次确认对话框：用于清空 / 移除等不可逆操作。
///
/// 确认返回 `true`；取消、点击遮罩或返回键关闭返回 `false`。
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(tr('取消')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}