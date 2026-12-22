import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/money_text.dart';

/// Soft-elevated KPI summary card used on Home, Reports, and Ledger screens.
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.label,
    this.value,
    this.centavos,
    this.dotColor = AppColors.primary,
    this.icon,
    this.subtitle,
    this.onTap,
    this.highlighted = false,
  }) : assert(
         value != null || centavos != null,
         'Either value or centavos must be provided.',
       );

  final String label;
  final String? value;
  final int? centavos;
  final Color dotColor;
  final IconData? icon;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final bgColor = highlighted ? AppColors.primary : AppColors.surface;
    final labelColor =
        highlighted ? AppColors.onPrimaryMuted : AppColors.textMuted;
    final valueColor = highlighted ? AppColors.onPrimary : AppColors.text;

    final content = Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: highlighted
                        ? AppColors.onPrimary.withValues(alpha: 0.16)
                        : dotColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    icon,
                    size: 16,
                    color: highlighted ? AppColors.onPrimary : dotColor,
                  ),
                ),
                const SizedBox(width: 8),
              ] else ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: highlighted ? AppColors.onPrimary : dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: labelColor,
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (centavos != null)
            MoneyText(
              centavos!,
              style: TextStyle(
                color: valueColor,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            )
          else
            Text(
              value!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: valueColor,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: labelColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        boxShadow: AppColors.cardShadow,
      ),
      child: onTap == null
          ? content
          : Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                child: content,
              ),
            ),
    );
  }
}
