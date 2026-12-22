// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// 统一样式的下拉选择框：圆角描边容器 + 可选前置图标，用于设置页与播放设置面板。
class StormSelectField<T> extends StatelessWidget {
  const StormSelectField({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.icon,
    this.height = 48,
  });

  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: p.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.divider),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: p.accent),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isExpanded: true,
                isDense: true,
                itemHeight: 48,
                borderRadius: BorderRadius.circular(12),
                dropdownColor: p.surface,
                icon: Icon(Icons.expand_more_rounded, color: p.textSecondary),
                style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                items: items,
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
