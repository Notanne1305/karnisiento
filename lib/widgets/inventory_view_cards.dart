import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/inventory/product_stock_details_screen.dart';
import 'package:karnisiento/services/inventory_stock_provider.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';

class InventoryStockCard extends StatelessWidget {
  const InventoryStockCard({
    super.key,
    required this.item,
    required this.suppliers,
    required this.onTap,
  });
  final ProductStock item;
  final Map<String, String> suppliers;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = item.status;
    final unit = item.product.isPieceBased ? 'pc' : 'kg';
    final statusText = status == StockStatus.out ? 'Out of stock' : 'Low stock';
    final total = stockTotal(item);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        onTap: onTap,
        label:
            '${item.product.name}, $total, ${status == StockStatus.healthy ? 'in stock' : statusText}, from ${item.lots.length} batches',
        child: ExcludeSemantics(
          child: SectionCard(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ProductPhoto(
                      photoUrl: item.product.photoUrl,
                      name: item.product.name,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.product.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (item.lots.isEmpty)
                            const Text('No stock')
                          else
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              children: [
                                MoneyText(
                                  item.product.isPieceBased
                                      ? lotPricePerKg(item.lots.first, item.product)
                                      : lotUnitPrice(item.lots.first, item.product),
                                  animate: false,
                                  suffix: '/${item.product.isPieceBased ? 'kg' : unit}',
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                if (item.product.isPieceBased)
                                  Text(
                                    'est. price ${formatPeso(lotUnitPrice(item.lots.first, item.product))}',
                                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                  ),
                                if (item.lots.length > 1)
                                  Text(
                                    '${item.lots.length} lots',
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        total,
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: item.level,
                    minHeight: 6,
                    backgroundColor: AppColors.neutralFill,
                    valueColor: AlwaysStoppedAnimation(
                      status == StockStatus.healthy
                          ? AppColors.primary
                          : AppColors.debtFg,
                    ),
                  ),
                ),
                if (status != StockStatus.healthy) ...[
                  const SizedBox(height: 8),
                  StatusPill(statusText, kind: 'low_stock'),
                ],
                if (item.lots.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'From',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final lot in item.lots.take(2))
                        _LotTag(
                          '${lotLabel(lot, suppliers)} · ${stockQuantity(lot.remainingQuantity, unit)}',
                        ),
                      if (item.lots.length > 2)
                        _LotTag('+ ${item.lots.length - 2} more'),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LotTag extends StatelessWidget {
  const _LotTag(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: AppColors.surfaceSubtle,
      border: Border.all(color: AppColors.border),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
    ),
  );
}

class BatchSourceThumbnail extends StatelessWidget {
  const BatchSourceThumbnail({
    super.key,
    required this.ownSlaughter,
    this.photoUrl,
    this.size = 64,
  });

  final bool ownSlaughter;
  final String? photoUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = photoUrl?.trim();
    if (url != null && url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _sourceArt(),
        ),
      );
    }
    return _sourceArt();
  }

  Widget _sourceArt() {
    final assetPath = ownSlaughter
        ? 'assets/live_pig.png'
        : 'assets/butchered_pig.png';
    final fallbackIcon = ownSlaughter
        ? Icons.kitchen_rounded
        : Icons.local_shipping_outlined;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Image.asset(
        assetPath,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Icon(
          fallbackIcon,
          color: AppColors.primary,
          size: size * 0.5,
        ),
      ),
    );
  }
}

class InventoryBatchCard extends StatelessWidget {
  const InventoryBatchCard({
    super.key,
    required this.code,
    required this.lots,
    required this.products,
    required this.onTap,
  });
  final String code;
  final List<InventoryBatch> lots;
  final Map<String, Product> products;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final first = lots.first;
    final own = first.source.toLowerCase().contains('slaughter');
    final depleted = isDepletedBatch(lots);
    String? photoUrl;
    for (final lot in lots) {
      final url = lot.photoUrl?.trim();
      if (url != null && url.isNotEmpty) {
        photoUrl = url;
        break;
      }
    }
    double weight(InventoryBatch lot, double qty) => lot.unit == 'kg'
        ? qty
        : qty *
              (lot.avgKgPerPiece ??
                  products[lot.productId]?.avgKgPerPiece ??
                  0);
    final received = lots.fold<double>(
      0,
      (sum, lot) => sum + weight(lot, lot.quantity),
    );
    final remaining = lots.fold<double>(
      0,
      (sum, lot) => sum + weight(lot, lot.remainingQuantity),
    );
    final sold = received > 0
        ? (1 - remaining / received).clamp(0.0, 1.0)
        : 0.0;
    final gain = lots.fold<int>(0, (sum, lot) {
      final price =
          lot.pricePerKgCentavos ??
          products[lot.productId]?.pricePerKgCentavos ??
          0;
      return sum +
          (weight(lot, lot.quantity) * price).round() -
          lot.costCentavos;
    });
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SectionCard(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BatchSourceThumbnail(
              ownSlaughter: own,
              photoUrl: photoUrl,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(code, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusPill(
                        own ? 'Own Slaughter' : 'Supplier',
                        status: own
                            ? StatusKind.ownSlaughter
                            : StatusKind.supplier,
                      ),
                      if (depleted)
                        const StatusPill(
                          'Depleted',
                          status: StatusKind.neutral,
                        ),
                      Text(
                        DateFormat('MMM d, yyyy')
                            .format(first.deliveryDate ?? stockLotDate(first)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('${received.toStringAsFixed(1)} kg received'),
                  Text('Sold ${(sold * 100).round()}%'),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: sold,
                      minHeight: 5,
                      backgroundColor: AppColors.neutralFill,
                      valueColor: const AlwaysStoppedAnimation(
                        AppColors.primary,
                      ),
                    ),
                  ),
                  if (own)
                    MoneyText(
                      gain,
                      animate: false,
                      prefix: 'Expected Gain ',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
