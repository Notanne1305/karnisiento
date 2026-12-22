import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_theme.dart';

/// Semantic status kinds mapped to accessible high-contrast pill colors.
enum StatusKind {
  paid,
  partial,
  overdue,
  lowStock,
  ownSlaughter,
  supplier,
  voided,
  neutral,
}

/// Colored status pill that always includes visible text (and optional icon).
class StatusPill extends StatelessWidget {
  const StatusPill(
    this.label, {
    super.key,
    this.kind = 'paid',
    this.status,
    this.icon,
  });

  final String label;

  /// Legacy string kind kept for compatibility (`paid`, `partial`, `debt`,
  /// `overdue`, `low_stock`, `own_slaughter`, `supplier`, `voided`).
  final String kind;

  /// Preferred strongly-typed status kind when provided.
  final StatusKind? status;
  final IconData? icon;

  StatusKind get _resolvedKind {
    if (status != null) return status!;
    return switch (kind.toLowerCase().trim()) {
      'paid' || 'in_stock' => StatusKind.paid,
      'partial' || 'due_soon' => StatusKind.partial,
      'supplier' => StatusKind.supplier,
      'own_slaughter' || 'own slaughter' || 'slaughter' =>
        StatusKind.ownSlaughter,
      'low_stock' || 'low stock' => StatusKind.lowStock,
      'voided' || 'archived' || 'neutral' => StatusKind.voided,
      'debt' || 'overdue' => StatusKind.overdue,
      _ => StatusKind.neutral,
    };
  }

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (_resolvedKind) {
      StatusKind.paid => (AppColors.paidBg, AppColors.paidFg),
      StatusKind.partial => (AppColors.partialBg, AppColors.partialFg),
      StatusKind.overdue || StatusKind.lowStock => (
        AppColors.debtBg,
        AppColors.debtFg,
      ),
      StatusKind.ownSlaughter => (
        AppColors.slaughterBg,
        AppColors.slaughterFg,
      ),
      StatusKind.supplier => (AppColors.supplierBg, AppColors.supplierFg),
      StatusKind.voided || StatusKind.neutral => (
        AppColors.voidedBg,
        AppColors.voidedFg,
      ),
    };

    final resolvedIcon =
        icon ??
        switch (_resolvedKind) {
          StatusKind.ownSlaughter => Icons.kitchen_outlined,
          StatusKind.supplier => Icons.local_shipping_outlined,
          _ => null,
        };

    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (resolvedIcon != null) ...[
              Icon(resolvedIcon, size: 13, color: fg),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
