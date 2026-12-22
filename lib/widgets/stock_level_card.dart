import 'package:flutter/material.dart';
import 'package:karnisiento/models/dashboard_data.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/status_pill.dart';

/// Card showing a product's remaining stock, visual level bar, and source badge.
class StockLevelCard extends StatelessWidget {
  const StockLevelCard({super.key, required this.item, required this.onTap});

  final StockSnapshotItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isLow = item.isLowStock;
    final barColor = isLow ? AppColors.debtFg : AppColors.primary;
    final qtyText = item.kgLeft % 1 == 0
        ? item.kgLeft.toStringAsFixed(0)
        : item.kgLeft.toStringAsFixed(1);

    final String sourceLabel;
    final StatusKind sourceKind;
    final rawSource = item.primarySource?.toLowerCase() ?? '';
    if (rawSource.contains('slaughter')) {
      sourceLabel = 'Own Slaughter';
      sourceKind = StatusKind.ownSlaughter;
    } else if (rawSource.contains('supplier')) {
      sourceLabel = 'Supplier';
      sourceKind = StatusKind.supplier;
    } else {
      sourceLabel = 'No stock';
      sourceKind = StatusKind.neutral;
    }

    return SizedBox(
      width: 172,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(color: AppColors.border),
          boxShadow: AppColors.cardShadow,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$qtyText ${item.product.sellUnit} left',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isLow ? AppColors.debtFg : AppColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                    child: LinearProgressIndicator(
                      value: item.levelRatio,
                      minHeight: 7,
                      backgroundColor: AppColors.neutralFill,
                      valueColor: AlwaysStoppedAnimation<Color>(barColor),
                    ),
                  ),
                  const SizedBox(height: 10),
                  StatusPill(sourceLabel, status: sourceKind),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
