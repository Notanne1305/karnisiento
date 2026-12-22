import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';

/// Row inside the Home "Needs attention" card with colored indicator, label,
/// trailing value, and chevron.
class AttentionRow extends StatelessWidget {
  const AttentionRow({
    super.key,
    required this.label,
    this.trailingText,
    this.dotColor,
    this.leadingIcon,
    this.leadingIconColor,
    this.onTap,
  });

  final String label;
  final String? trailingText;
  final Color? dotColor;
  final IconData? leadingIcon;
  final Color? leadingIconColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            if (leadingIcon != null)
              Icon(
                leadingIcon,
                size: 18,
                color: leadingIconColor ?? AppColors.paidFg,
              )
            else
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: dotColor ?? AppColors.partialFg,
                  shape: BoxShape.circle,
                ),
              ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (trailingText != null && trailingText!.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                trailingText!,
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
            if (onTap != null) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.textMuted,
              ),
            ],
          ],
        ),
      ),
    );

    if (onTap == null) return content;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: content,
      ),
    );
  }
}
