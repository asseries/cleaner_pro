import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/models.dart';
import '../theme.dart';

/// Topilgan bitta element uchun qator.
class ItemTile extends StatefulWidget {
  const ItemTile({
    super.key,
    required this.item,
    required this.maxBytes,
    required this.onToggle,
    required this.accent,
    this.index = 0,
  });

  final CleanItem item;
  final int maxBytes;
  final ValueChanged<bool> onToggle;
  final Color accent;
  final int index;

  @override
  State<ItemTile> createState() => _ItemTileState();
}

class _ItemTileState extends State<ItemTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final ratio = widget.maxBytes == 0
        ? 0.0
        : (item.bytes / widget.maxBytes).clamp(0.02, 1.0);

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => widget.onToggle(!item.selected),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: _hover ? AppColors.surfaceStrong : AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: item.selected
                  ? widget.accent.withValues(alpha: 0.45)
                  : AppColors.stroke,
            ),
          ),
          child: Row(
            children: [
              _Check(
                value: item.selected,
                accent: widget.accent,
                onChanged: widget.onToggle,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                        if (item.special != null) ...[
                          const SizedBox(width: 8),
                          const _Badge('maxsus amal'),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textFaint,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: ratio),
                        duration: Duration(
                          milliseconds: 500 + widget.index * 25,
                        ),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) => LinearProgressIndicator(
                          value: v,
                          minHeight: 3,
                          backgroundColor: AppColors.stroke,
                          valueColor: AlwaysStoppedAnimation(
                            item.selected ? widget.accent : AppColors.textFaint,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 84,
                child: Text(
                  formatBytes(item.bytes),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: item.selected ? AppColors.text : AppColors.textFaint,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({
    required this.value,
    required this.accent,
    required this.onChanged,
  });

  final bool value;
  final Color accent;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 19,
        height: 19,
        decoration: BoxDecoration(
          color: value ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: value ? accent : AppColors.strokeStrong,
            width: 1.5,
          ),
        ),
        child: value
            ? const Icon(Icons.check_rounded, size: 13, color: Colors.white)
            : null,
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: AppColors.warning.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 10,
        color: AppColors.warning,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
