import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/inventory/inventory_batch_details_screen.dart';
import 'package:karnisiento/screens/inventory/inventory_item_details_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/services/inventory_stock_provider.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/stock_fifo.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/stock_adjustment_dialog.dart';
import 'package:karnisiento/widgets/typed_confirmation_dialog.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

String lotLabel(InventoryBatch lot, Map<String, String> suppliers) {
  if (lot.source.toLowerCase().contains('slaughter')) {
    return lot.batchId ?? lot.referenceId ?? lot.id;
  }
  final delivery = lot.batchId ?? lot.referenceId;
  if (delivery != null && delivery.isNotEmpty && delivery != lot.id) {
    return delivery;
  }
  final name = suppliers[lot.supplierId] ?? 'Supplier';
  final date = lot.deliveryDate ?? lot.createdAt;
  return date == null ? name : '$name · ${DateFormat('MMM d').format(date)}';
}

String stockQuantity(double value, String unit) => unit == 'kg'
    ? '${value.toStringAsFixed(1)} kg'
    : '${value % 1 == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(1)} pcs';

String stockTotal(ProductStock item) => item.product.isPieceBased
    ? '${stockQuantity(item.quantity, 'pc')} · ${item.weight.toStringAsFixed(1)} kg'
    : stockQuantity(item.quantity, 'kg');

int lotUnitPrice(InventoryBatch lot, Product product) {
  final perKg = lot.pricePerKgCentavos ?? product.pricePerKgCentavos;
  return product.isPieceBased
      ? (perKg * (lot.avgKgPerPiece ?? product.avgKgPerPiece ?? 0)).round()
      : perKg;
}

int lotPricePerKg(InventoryBatch lot, Product product) =>
    lot.pricePerKgCentavos ?? product.pricePerKgCentavos;

class ProductStockDetailsScreen extends StatelessWidget {
  const ProductStockDetailsScreen({
    super.key,
    required this.productId,
    this.stockProvider,
  });
  final String productId;
  final InventoryStockProvider? stockProvider;

  @override
  Widget build(BuildContext context) {
    final provider = stockProvider;
    if (provider != null) {
      return ChangeNotifierProvider.value(
        value: provider,
        child: _ProductDetails(productId: productId),
      );
    }
    return ChangeNotifierProvider(
      create: (context) =>
          InventoryStockProvider(context.read<InventoryService>()),
      child: _ProductDetails(productId: productId),
    );
  }
}

class _ProductDetails extends StatefulWidget {
  const _ProductDetails({required this.productId});
  final String productId;

  @override
  State<_ProductDetails> createState() => _ProductDetailsState();
}

class _ProductDetailsState extends State<_ProductDetails> {
  bool busy = false;
  bool showUsed = false;
  Stream<List<InventoryBatch>>? usedStream;

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not complete the action: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editThreshold(ProductStock item) async {
    final value = await showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ThresholdSheet(
        initial: item.product.lowStockKg,
        unit: item.product.isPieceBased ? 'pcs' : 'kg',
      ),
    );
    if (value == null || !mounted) return;
    await run(
      () => context.read<InventoryService>().updateLowStockThreshold(
        widget.productId,
        value,
      ),
    );
  }

  Future<void> adjust(ProductStock item, {InventoryBatch? chosen}) async {
    if (item.lots.isEmpty) return;
    final result = await showStockAdjustmentDialog(
      context,
      item.product.isPieceBased ? 'pcs' : 'kg',
    );
    if (result == null || !mounted) return;
    final lots = chosen == null ? item.lots : [chosen];
    final available = lots.fold<double>(
      0,
      (sum, lot) => sum + lot.remainingQuantity,
    );
    if (result.quantity < -available) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Adjustment exceeds the available stock.'),
        ),
      );
      return;
    }
    await run(() async {
      final service = context.read<InventoryService>();
      if (result.quantity > 0) {
        await service.adjustStock(
          batchId: lots.first.id,
          quantityChanged: result.quantity,
          reason: result.reason,
        );
        return;
      }
      var remaining = -result.quantity;
      for (final lot in lots) {
        if (remaining <= 0) break;
        final amount = remaining < lot.remainingQuantity
            ? remaining
            : lot.remainingQuantity;
        await service.adjustStock(
          batchId: lot.id,
          quantityChanged: -amount,
          reason: result.reason,
        );
        remaining -= amount;
      }
    });
  }

  Future<void> editPrice(InventoryBatch lot, int fallback) async {
    final price = await showDialog<int>(
      context: context,
      builder: (_) => EditPriceDialog(
        initialPriceCentavos: lot.pricePerKgCentavos ?? fallback,
      ),
    );
    if (price == null || !mounted) return;
    await run(
      () => context.read<InventoryService>().updateLotSellingPrice(
        batchId: lot.id,
        pricePerKgCentavos: price,
        reason: 'Manual price edit',
      ),
    );
  }

  Future<void> openBatch(InventoryBatch lot) async {
    await run(() async {
      final service = context.read<InventoryService>();
      final code = lot.batchId ?? lot.referenceId ?? lot.id;
      final group = await service.watchBatchGroup(code).first;
      if (!mounted) return;
      final products = context.read<InventoryStockProvider>().products;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => InventoryBatchDetailsScreen(
            batchId: code,
            batches: group,
            products: products,
            oldestStockDate: stockLotDate(lot),
          ),
        ),
      );
    });
  }

  Future<void> archive(ProductStock item) async {
    if (item.quantity > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Remove the remaining stock before archiving this product.',
          ),
        ),
      );
      return;
    }
    final confirmed = await TypedConfirmationDialog.show(
      context,
      title: 'Archive product?',
      message:
          'The product can be restored later. Type the product name or ID to confirm.',
      confirmLabel: 'Archive',
      acceptedValues: [item.product.name, item.product.id],
    );
    if (!confirmed || !mounted) return;
    await run(() async {
      await context.read<InventoryService>().archiveProduct(item.product.id);
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> delete(ProductStock item) async {
    if (busy) return;
    final confirmed = await TypedConfirmationDialog.show(
      context,
      title: 'Permanently delete product?',
      message: 'This cannot be undone. Products with stock batches or sales history cannot be deleted. Type the product name or ID to confirm.',
      confirmLabel: 'Delete permanently',
      acceptedValues: [item.product.name, item.product.id],
    );
    if (!confirmed || !mounted) return;
    await run(() async {
      await context.read<InventoryService>().deleteProduct(item.product.id);
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<InventoryStockProvider>();
    final state = provider.state;
    final matches =
        (state is InventoryStockData ? state.items : const <ProductStock>[])
            .where((item) => item.product.id == widget.productId);
    final item = matches.isEmpty ? null : matches.first;
    return Scaffold(
      appBar: const KarniAppBar(title: 'Product stock'),
      body: state is InventoryStockError
          ? ErrorState(message: '${state.error}', onRetry: provider.refresh)
          : state is InventoryStockLoading
          ? const SkeletonList()
          : item == null
          ? const EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'Product unavailable',
            )
          : _buildStockList(context, provider, item),
    );
  }

  Widget _buildStockList(
    BuildContext context,
    InventoryStockProvider provider,
    ProductStock item,
  ) {
    final fifoLots = fifoLotsForProduct(item.product.id, item.lots);
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (provider.isFromCache) const OfflineBanner(),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ProductPhoto(
                    photoUrl: item.product.photoUrl,
                    name: item.product.name,
                    size: 56,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.product.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Current stock',
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      stockTotal(item),
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      item.product.isPieceBased
                          ? 'Sold by piece · weight shown in kg'
                          : 'Sold by kg',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              if (item.status != StockStatus.healthy)
                const SizedBox(height: 10),
              if (item.status != StockStatus.healthy)
                StatusPill(
                  item.status == StockStatus.low ? 'Low stock' : 'Out of stock',
                  kind: 'low_stock',
                ),
              if (fifoLots.isNotEmpty)
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    MoneyText(
                      lotPricePerKg(fifoLots.first, item.product),
                      animate: false,
                      prefix: 'Current price ',
                      suffix: '/kg',
                    ),
                    if (item.product.isPieceBased)
                      Text(
                        'est. price ${formatPeso(lotUnitPrice(fifoLots.first, item.product))}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                  ],
                ),
              const Divider(height: 24),
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Alert when stock is at or below'),
                  subtitle: Text(
                    stockQuantity(
                      item.product.lowStockKg,
                      item.product.sellUnit,
                    ),
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: busy ? null : () => editThreshold(item),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const SectionHeader(title: 'Batches'),
        if (fifoLots.isEmpty) const SectionCard(child: Text('No stock')),
        for (var i = 0; i < fifoLots.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _StockBatchCard(
              lot: fifoLots[i],
              product: item.product,
              supplierNames: provider.supplierNames,
              isCurrent: i == 0,
              busy: busy,
              onOpen: () => openBatch(fifoLots[i]),
              onEditPrice: () =>
                  editPrice(fifoLots[i], item.product.pricePerKgCentavos),
              onAdjust: () => adjust(item, chosen: fifoLots[i]),
            ),
          ),
        SectionCard(
          child: Material(
            type: MaterialType.transparency,
            child: ExpansionTile(
              title: const Text('Used up batches'),
              onExpansionChanged: (expanded) {
                setState(() {
                  showUsed = expanded;
                  if (expanded) {
                    usedStream ??= context
                        .read<InventoryService>()
                        .watchUsedProductLots(widget.productId);
                  }
                });
              },
              children: [
                if (showUsed && usedStream != null)
                  StreamBuilder<List<InventoryBatch>>(
                    stream: usedStream,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Text(
                          'Could not load batches: ${snapshot.error}',
                        );
                      }
                      if (!snapshot.hasData) {
                        return const CircularProgressIndicator();
                      }
                      if (snapshot.data!.isEmpty) {
                        return const Text('No used up batches');
                      }
                      return Column(
                        children: [
                          for (final lot in snapshot.data!.take(5))
                            ListTile(
                              title: Text(
                                lotLabel(lot, provider.supplierNames),
                              ),
                              subtitle: Text(
                                '${DateFormat('MMM d, yyyy').format(stockLotDate(lot))} · ${stockQuantity(lot.quantity, item.product.sellUnit)}',
                              ),
                              trailing: MoneyText(
                                lot.pricePerKgCentavos ??
                                    item.product.pricePerKgCentavos,
                                animate: false,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        DangerZone(
          description: 'Archive this product after its remaining stock has been removed.',
          children: [
            OutlinedButton.icon(
              onPressed: busy ? null : () => archive(item),
              icon: const Icon(Icons.archive_outlined),
              label: const Text('Archive Product'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.debtFg,
                side: const BorderSide(color: AppColors.debtFg),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: busy ? null : () => delete(item),
              icon: const Icon(Icons.delete_forever_outlined),
              label: const Text('Delete Product Permanently'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.debtFg,
                side: const BorderSide(color: AppColors.debtFg),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StockBatchCard extends StatelessWidget {
  const _StockBatchCard({
    required this.lot,
    required this.product,
    required this.supplierNames,
    required this.isCurrent,
    required this.busy,
    required this.onOpen,
    required this.onEditPrice,
    required this.onAdjust,
  });

  final InventoryBatch lot;
  final Product product;
  final Map<String, String> supplierNames;
  final bool isCurrent;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onEditPrice;
  final VoidCallback onAdjust;

  @override
  Widget build(BuildContext context) {
    final isSlaughter = lot.source.toLowerCase().contains('slaughter');
    final date = lot.createdAt ?? lot.deliveryDate;
    final quantity = stockQuantity(lot.remainingQuantity, product.sellUnit);
    final originalQuantity = stockQuantity(lot.quantity, product.sellUnit);

    return SectionCard(
      padding: 0,
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        lotLabel(lot, supplierNames),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (isCurrent) ...[
                      const SizedBox(width: 8),
                      const StatusPill(
                        'Current stock',
                        kind: 'paid',
                        icon: Icons.inventory_2_outlined,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    StatusPill(
                      isSlaughter ? 'Own slaughter' : 'Supplier delivery',
                      kind: isSlaughter ? 'own_slaughter' : 'supplier',
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        date == null
                            ? 'Date not recorded'
                            : DateFormat('MMM d, yyyy').format(date),
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: AppColors.textMuted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  quantity,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(
                  'available of $originalQuantity',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    MoneyText(
                      lotPricePerKg(lot, product),
                      animate: false,
                      prefix: isCurrent ? 'Current price ' : '',
                      suffix: '/kg',
                    ),
                    if (product.isPieceBased) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'est. price ${formatPeso(lotUnitPrice(lot, product))}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    onPressed: busy ? null : onEditPrice,
                    icon: const Icon(Icons.sell_outlined, size: 18),
                    label: const Text('Edit price'),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    onPressed: busy ? null : onAdjust,
                    icon: const Icon(Icons.tune, size: 18),
                    label: const Text('Adjust stock'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThresholdSheet extends StatefulWidget {
  const _ThresholdSheet({required this.initial, required this.unit});
  final double initial;
  final String unit;
  @override
  State<_ThresholdSheet> createState() => _ThresholdSheetState();
}

class _ThresholdSheetState extends State<_ThresholdSheet> {
  late final controller = TextEditingController(
    text: widget.initial.toString(),
  );
  String? error;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      20,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextField(
            label: 'Alert threshold (${widget.unit})',
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            errorText: error,
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              final value = double.tryParse(controller.text.trim());
              if (value == null || !value.isFinite || value < 0) {
                setState(() => error = 'Enter a valid non-negative quantity.');
                return;
              }
              Navigator.pop(context, value);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
