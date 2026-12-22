import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/inventory/inventory_item_details_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/services/inventory_stock_provider.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/batch_photo_thumbnail.dart';
import 'package:karnisiento/widgets/typed_confirmation_dialog.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class InventoryBatchDetailsScreen extends StatefulWidget {
  const InventoryBatchDetailsScreen({
    super.key,
    required this.batchId,
    required this.batches,
    required this.products,
    required this.oldestStockDate,
  });

  final String batchId;
  final List<InventoryBatch> batches;
  final Map<String, Product> products;
  final DateTime? oldestStockDate;

  @override
  State<InventoryBatchDetailsScreen> createState() =>
      _InventoryBatchDetailsScreenState();
}

class _InventoryBatchDetailsScreenState
    extends State<InventoryBatchDetailsScreen> {
  Stream<List<Product>>? _productsStream;
  Stream<List<InventoryBatch>>? _batchesStream;
  Stream<String?>? _registrationPhotoStream;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    try {
      final service = context.read<InventoryService>();
      _productsStream = service.watchActiveProducts();
      _batchesStream = service.watchActiveBatches();
      if (widget.batches.any(
        (batch) =>
            batch.source.toLowerCase() == 'own slaughter' &&
            (batch.photoUrl == null || batch.photoUrl!.isEmpty),
      )) {
        _registrationPhotoStream = service.watchLivePigBatchPhoto(
          widget.batchId,
        );
      }
    } on ProviderNotFoundException {
      _productsStream = null;
      _batchesStream = null;
    }
  }

  DateTime _stockDate(InventoryBatch batch) =>
      batch.createdAt ??
      batch.deliveryDate ??
      DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> _runBatchAction({required bool archive}) async {
    final confirmed = await TypedConfirmationDialog.show(
      context,
      title: archive ? 'Archive entire batch?' : 'Delete entire batch?',
      message: archive
          ? 'Every product entry in batch ${widget.batchId} will be archived and can be restored later. Type the batch code or an entry ID to confirm.'
          : 'This permanently deletes every product entry in batch ${widget.batchId}. This cannot be undone. Type the batch code or an entry ID to confirm.',
      confirmLabel: archive ? 'Archive batch' : 'Delete permanently',
      acceptedValues: [
        widget.batchId,
        ...widget.batches.map((batch) => batch.id),
      ],
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final service = context.read<InventoryService>();
      if (archive) {
        await service.archiveBatchGroup(widget.batchId);
      } else {
        await service.deleteBatchGroup(widget.batchId);
      }
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(content: Text(archive ? 'Batch archived.' : 'Batch deleted.')),
      );
    } on FirebaseException catch (error) {
      _showMessage('Could not update batch: ${error.message ?? error.code}');
    } on StateError catch (error) {
      _showMessage(error.message);
    } on ArgumentError catch (error) {
      _showMessage(error.message?.toString() ?? 'The batch code is invalid.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  List<InventoryBatch> _matchingBatches(
    List<InventoryBatch> allBatches,
    Map<String, Product> products,
  ) {
    final group = allBatches
        .where(
          (batch) =>
              (batch.batchId ?? batch.referenceId ?? batch.id) ==
                  widget.batchId &&
              products.containsKey(batch.productId),
        )
        .toList();
    final active = group
        .where((batch) => batch.remainingQuantity > 0)
        .toList();
    final matching = active.isNotEmpty ? active : group;
    matching.sort((a, b) {
      final productComparison = products[a.productId]!.name.compareTo(
        products[b.productId]!.name,
      );
      if (productComparison != 0) return productComparison;
      return _stockDate(a).compareTo(_stockDate(b));
    });
    return matching;
  }

  DateTime? _resolveOldestStockDate(List<InventoryBatch> batches) {
    final dated =
        batches
            .where(
              (batch) => batch.createdAt != null || batch.deliveryDate != null,
            )
            .toList()
          ..sort((a, b) => _stockDate(a).compareTo(_stockDate(b)));
    return dated.isEmpty ? widget.oldestStockDate : _stockDate(dated.first);
  }

  @override
  Widget build(BuildContext context) {
    if (_productsStream == null || _batchesStream == null) {
      return _buildScaffold(
        context,
        _matchingBatches(widget.batches, widget.products),
        widget.products,
      );
    }

    return StreamBuilder<List<Product>>(
      stream: _productsStream,
      initialData: widget.products.values.toList(),
      builder: (context, productSnapshot) {
        final products = productSnapshot.hasData
            ? {for (final product in productSnapshot.data!) product.id: product}
            : widget.products;
        return StreamBuilder<List<InventoryBatch>>(
          stream: _batchesStream,
          initialData: widget.batches,
          builder: (context, batchSnapshot) {
            final rawBatches = batchSnapshot.data ?? widget.batches;
            final matching = _matchingBatches(rawBatches, products);
            if (_registrationPhotoStream == null) {
              return _buildScaffold(context, matching, products);
            }
            return StreamBuilder<String?>(
              stream: _registrationPhotoStream,
              builder: (context, photoSnapshot) => _buildScaffold(
                context,
                matching,
                products,
                registrationPhotoUrl: photoSnapshot.data,
                photoLoadFailed: photoSnapshot.hasError,
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    List<InventoryBatch> batches,
    Map<String, Product> products, {
    String? registrationPhotoUrl,
    bool photoLoadFailed = false,
  }) {
    final headerBatch = batches.isNotEmpty
        ? batches.first
        : (widget.batches.isNotEmpty ? widget.batches.first : null);
    final photoUrl = headerBatch?.photoUrl ?? registrationPhotoUrl;
    final oldestStockDate = _resolveOldestStockDate(batches);
    final depleted = isDepletedBatch(batches);
    return Scaffold(
      appBar: KarniAppBar(title: 'Batch ${widget.batchId}'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (headerBatch != null)
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                headerBatch.source,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                oldestStockDate == null
                                    ? 'Date not recorded'
                                    : 'Received ${DateFormat('MMM d, yyyy').format(oldestStockDate)}',
                                style: const TextStyle(
                                  color: AppColors.textMuted,
                                ),
                              ),
                              if (depleted)
                                const Padding(
                                  padding: EdgeInsets.only(top: 8),
                                  child: StatusPill(
                                    'Depleted',
                                    status: StatusKind.neutral,
                                  ),
                                ),
                              if (photoLoadFailed &&
                                  (photoUrl == null || photoUrl.isEmpty))
                                const Padding(
                                  padding: EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Could not load batch photo.',
                                    style: TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (photoUrl != null && photoUrl.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          BatchPhotoThumbnail(photoUrl: photoUrl),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            const Text(
              'Products in this batch',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (batches.isEmpty)
              const SectionCard(
                child: Text('No active stock remaining in this batch.'),
              )
            else
              ...batches.map((batch) {
                final product = products[batch.productId]!;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SectionCard(
                    padding: 0,
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      child: ProductListTile(
                        photoUrl: product.photoUrl,
                        name: product.name,
                        subtitle:
                            'Remaining: '
                            '${batch.remainingQuantity.toStringAsFixed(batch.remainingQuantity % 1 == 0 ? 0 : 1)} '
                            '${batch.unit} · Cost: '
                            '${batch.costPerKgCentavos == null ? 'Not recorded' : '${formatPeso(batch.costPerKgCentavos!)} / kg'}',
                        trailingTop: Text(
                          '${formatPeso(batch.pricePerKgCentavos ?? product.pricePerKgCentavos)} / kg',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailingBottom: const Icon(
                          Icons.chevron_right,
                          color: AppColors.textMuted,
                          size: 20,
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => InventoryItemDetailsScreen(
                              product: product,
                              batch: batch,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            const SizedBox(height: 20),
            DangerZone(
              description:
                  'These actions affect every product entry in batch ${widget.batchId}. Deletion is permanent and requires the batch code or an entry ID.',
              children: [
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _runBatchAction(archive: true),
                  icon: const Icon(Icons.archive_outlined),
                  label: const Text('Archive Entire Batch'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.debtFg,
                    side: const BorderSide(color: AppColors.debtFg),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _runBatchAction(archive: false),
                  icon: const Icon(Icons.delete_forever_outlined),
                  label: const Text('Delete Entire Batch Permanently'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.debtFg,
                    side: const BorderSide(color: AppColors.debtFg),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
