import 'package:flutter/material.dart';

/// 목표 유형 배지(아이콘 + 유형별 틴트). 목표 탭·홈 공용.
class TypeBadge extends StatelessWidget {
  const TypeBadge({super.key, required this.type, this.size = 42});

  final String type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, bg, fg) = switch (type) {
      'habit' => (
        Icons.repeat,
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      'saving' => (
        Icons.savings,
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      _ => (Icons.flag, scheme.primaryContainer, scheme.onPrimaryContainer),
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.31),
      ),
      child: Icon(icon, size: size * 0.48, color: fg),
    );
  }
}
