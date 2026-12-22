import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/inventory_log.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/models/stock_adjustment.dart';
import 'package:karnisiento/services/history_receipt_pdf.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/typed_confirmation_dialog.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

class InventoryItemDetailsScreen extends StatefulWidget {
  const InventoryItemDetailsScreen({
    super.key,
    required this.product,
    required this.batch,
  });

  final Product product;
  final InventoryBatch batch;

  @override
  State<InventoryItemDetailsScreen> createState() =>
      _InventoryItemDetailsScreenState();
}

class _InventoryItemDetailsScreenState
    extends State<InventoryItemDetailsScreen> {
  bool _busy = false;
  late int _priceCentavos;
  late double _remainingQuantity;
  late List<Map<String, dynamic>> _priceHistory;

  @override
  void initState() {
    super.initState();
    _priceCentavos =
        widget.batch.pricePerKgCentavos ?? widget.product.pricePerKgCentavos;
    _remainingQuantity = widget.batch.remainingQuantity;
    _priceHistory = widget.batch.priceHistory
        .map((entry) => Map<String, dynamic>.from(entry))
        .toList();
  }

  Future<void> _updatePrice() async {
    final price = await showDialog<int>(
      context: context,
      builder: (_) => _EditPriceDialog(initialPriceCentavos: _priceCentavos),
    );
    if (price == null || !mounted) return;
    final saved = await _perform(
      () => context.read<InventoryService>().updateLotSellingPrice(
        batchId: widget.batch.id,
        pricePerKgCentavos: price,
        reason: 'Manual price edit',
      ),
    );
    if (saved && mounted) {
      setState(() {
        _priceCentavos = price;
        _priceHistory = [
          ..._priceHistory,
          {
            'pricePerKgCentavos': price,
            'changedAt': Timestamp.now(),
            'reason': 'Manual price edit',
          },
        ];
      });
    }
  }

  Future<void> _adjustStock() async {
    final quantityController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var reason = StockAdjustmentReason.spoilage;
    var isIncrease = false;
    final result =
        await showDialog<({double quantity, StockAdjustmentReason reason})>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: const Text('Adjust Stock'),
              content: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: false, label: Text('Decrease')),
                          ButtonSegment(value: true, label: Text('Increase')),
                        ],
                        selected: {isIncrease},
                        onSelectionChanged: (value) =>
                            setDialogState(() => isIncrease = value.first),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: quantityController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Quantity (${widget.batch.unit})',
                        ),
                        validator: (text) {
                          final quantity = double.tryParse(text?.trim() ?? '');
                          return quantity == null ||
                                  !quantity.isFinite ||
                                  quantity <= 0
                              ? 'Enter a quantity greater than zero.'
                              : null;
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<StockAdjustmentReason>(
                        initialValue: reason,
                        decoration: const InputDecoration(labelText: 'Reason'),
                        items: StockAdjustmentReason.values
                            .map(
                              (item) => DropdownMenuItem(
                                value: item,
                                child: Text(item.label),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() {
                              reason = value;
                              if (reason !=
                                  StockAdjustmentReason.countCorrection) {
                                isIncrease = false;
                              }
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!formKey.currentState!.validate()) return;
                    final value = double.tryParse(
                      quantityController.text.trim(),
                    );
                    if (value == null) return;
                    Navigator.pop(dialogContext, (
                      quantity: isIncrease ? value : -value,
                      reason: reason,
                    ));
                  },
                  child: const Text('Save Adjustment'),
                ),
              ],
            ),
          ),
        );
    quantityController.dispose();
    if (result == null || !mounted) return;
    double? remainingQuantity;
    await _perform(() async {
      remainingQuantity = await context.read<InventoryService>().adjustStock(
        batchId: widget.batch.id,
        quantityChanged: result.quantity,
        reason: result.reason,
      );
    });
    if (remainingQuantity != null && mounted) {
      setState(() => _remainingQuantity = remainingQuantity!);
    }
  }

  Future<void> _archiveProductFromBatch() async {
    await _runBatchItemAction(archive: true);
  }

  Future<void> _deleteProductFromBatch() async {
    await _runBatchItemAction(archive: false);
  }

  Future<void> _runBatchItemAction({required bool archive}) async {
    final batchCode =
        widget.batch.batchId ?? widget.batch.referenceId ?? widget.batch.id;
    final confirmed = await TypedConfirmationDialog.show(
      context,
      title: archive
          ? 'Archive product from this batch?'
          : 'Permanently delete product from this batch?',
      message: archive
          ? 'Only this product entry in batch $batchCode will be archived. The catalog product stays available for future batches.'
          : 'This permanently deletes this product entry from batch $batchCode. The catalog product stays available. Type its name or a batch ID to confirm.',
      confirmLabel: archive ? 'Archive' : 'Delete permanently',
      acceptedValues: [widget.product.name, batchCode, widget.batch.id],
    );
    if (!confirmed || !mounted) return;

    final succeeded = await _perform(() async {
      final service = context.read<InventoryService>();
      if (archive) {
        await service.archiveBatch(widget.batch.id);
      } else {
        await service.deleteBatch(widget.batch.id);
      }
    });
    if (succeeded && mounted) Navigator.pop(context);
  }

  Future<bool> _perform(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      return true;
    } on FirebaseException catch (error) {
      _showMessage('Could not save changes: ${error.message ?? error.code}');
    } on StateError catch (error) {
      _showMessage(error.message);
    } on ArgumentError catch (error) {
      _showMessage(error.message?.toString() ?? 'The value is invalid.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return false;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: KarniAppBar(title: widget.product.name),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.product.name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Source: ${widget.batch.source}',
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                  Text(
                    'Batch: ${widget.batch.batchId ?? widget.batch.referenceId ?? widget.batch.id}',
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                  const Divider(height: 24),
                  Text(
                    '${_remainingQuantity.toStringAsFixed(2)} ${widget.batch.unit} remaining',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Selling price: ${formatPeso(_priceCentavos)} / kg',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Cost price: ${widget.batch.costPerKgCentavos == null ? 'Not recorded' : '${formatPeso(widget.batch.costPerKgCentavos!)} / kg'}',
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (_busy) const LinearProgressIndicator(),
            const SizedBox(height: 6),
            ElevatedButton.icon(
              onPressed: _busy ? null : _updatePrice,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit Price'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : _adjustStock,
              icon: const Icon(Icons.tune),
              label: const Text('Adjust Stock'),
            ),
            const SizedBox(height: 20),
            _PriceHistorySection(
              entries: _priceHistory,
              unit: 'kg',
              productName: widget.product.name,
              batchLabel:
                  widget.batch.batchId ??
                  widget.batch.referenceId ??
                  widget.batch.id,
              source: widget.batch.source,
              currentPriceCentavos: _priceCentavos,
            ),
            const SizedBox(height: 20),
            _StockMovementSection(
              key: ValueKey('stock-history-${widget.batch.id}'),
              batchId: widget.batch.id,
              unit: widget.batch.unit,
              productName: widget.product.name,
              batchLabel:
                  widget.batch.batchId ??
                  widget.batch.referenceId ??
                  widget.batch.id,
              source: widget.batch.source,
              remainingQuantity: _remainingQuantity,
            ),
            const SizedBox(height: 20),
            DangerZone(
              description: 'These actions affect only this product in the current batch. The product remains available for future batches.',
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _archiveProductFromBatch,
                  icon: const Icon(Icons.archive_outlined),
                  label: const Text('Archive Product from This Batch'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.debtFg,
                    side: const BorderSide(color: AppColors.debtFg),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _deleteProductFromBatch,
                  icon: const Icon(Icons.delete_forever_outlined),
                  label: const Text(
                    'Delete Product from This Batch Permanently',
                  ),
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

class _StockMovementSection extends StatefulWidget {
  const _StockMovementSection({
    super.key,
    required this.batchId,
    required this.unit,
    required this.productName,
    required this.batchLabel,
    required this.source,
    required this.remainingQuantity,
  });

  final String batchId;
  final String unit;
  final String productName;
  final String batchLabel;
  final String source;
  final double remainingQuantity;

  @override
  State<_StockMovementSection> createState() => _StockMovementSectionState();
}

class _StockMovementSectionState extends State<_StockMovementSection> {
  StreamSubscription<List<InventoryLog>>? _subscription;
  List<InventoryLog> _logs = const [];
  bool _hasLoaded = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant _StockMovementSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.batchId != widget.batchId) {
      _subscription?.cancel();
      _hasLoaded = false;
      _error = null;
      _logs = const [];
      _subscribe();
    }
  }

  void _subscribe() {
    _subscription = context
        .read<InventoryService>()
        .watchInventoryLogs(batchId: widget.batchId)
        .listen(
          (logs) {
            if (!mounted) return;
            setState(() {
              _logs = logs
                  .where((log) => log.batchId == widget.batchId)
                  .toList();
              _hasLoaded = true;
              _error = null;
            });
          },
          onError: (Object error) {
            if (!mounted) return;
            setState(() {
              _error = error;
              _hasLoaded = true;
            });
          },
        );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);
    if (_error != null && _logs.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Stock Movement History'),
          const SizedBox(height: 8),
          SectionCard(child: Text('Could not load stock movements: $_error')),
        ],
      );
    }
    if (!_hasLoaded) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: 'Stock Movement History'),
          SizedBox(height: 8),
          Center(child: CircularProgressIndicator()),
        ],
      );
    }
    return _HistoryPreviewSection<InventoryLog>(
      title: 'Stock Movement History',
      emptyMessage: 'No stock movements have been recorded for this batch.',
      items: _logs,
      itemBuilder: (context, log) => _MovementRow(log: log, unit: widget.unit),
      onPrint: () async {
        try {
          final bytes =
              await HistoryReceiptPdfBuilder.buildStockMovementReceipt(
                productName: widget.productName,
                batchLabel: widget.batchLabel,
                source: widget.source,
                unit: widget.unit,
                remainingQuantity: widget.remainingQuantity,
                logs: _logs,
              );
          await Printing.layoutPdf(onLayout: (_) async => bytes);
        } catch (error) {
          if (!mounted) return;
          messenger.showSnackBar(
            SnackBar(content: Text('Could not print stock history: $error')),
          );
        }
      },
    );
  }
}

class _MovementRow extends StatelessWidget {
  const _MovementRow({required this.log, required this.unit});
  final InventoryLog log;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final isOut = log.type == InventoryLogType.outStock;
    final quantity = log.type == InventoryLogType.adjustment
        ? log.quantity
        : (isOut ? -log.quantity : log.quantity);
    final prefix = quantity > 0 ? '+' : '';
    final date = DateFormat('MMM d, yyyy · h:mm a').format(log.timestamp);
    return ListTile(
      title: Text(
        log.reason,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text('$date · ${log.type.wireValue}'),
      trailing: Text(
        '$prefix${quantity.toStringAsFixed(quantity % 1 == 0 ? 0 : 2)} $unit',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: quantity < 0 ? AppColors.debtFg : AppColors.paidFg,
        ),
      ),
    );
  }
}

class _PriceHistoryEntry {
  const _PriceHistoryEntry({
    required this.pricePerKgCentavos,
    required this.reason,
    this.changedAt,
    this.note,
    this.previousPriceCentavos,
  });

  final int pricePerKgCentavos;
  final String reason;
  final DateTime? changedAt;
  final String? note;
  final int? previousPriceCentavos;
}

class _HistoryPreviewSection<T> extends StatelessWidget {
  const _HistoryPreviewSection({
    required this.title,
    required this.emptyMessage,
    required this.items,
    required this.itemBuilder,
    this.maxPreviewItems = 2,
    this.onPrint,
  });

  final String title;
  final String emptyMessage;
  final List<T> items;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final int maxPreviewItems;
  final Future<void> Function()? onPrint;

  @override
  Widget build(BuildContext context) {
    final preview = items.take(maxPreviewItems).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: title,
          actionLabel: items.isNotEmpty ? 'See all' : null,
          onAction: items.isNotEmpty
              ? () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => _FullHistoryScreen<T>(
                      title: title,
                      items: items,
                      itemBuilder: itemBuilder,
                      onPrint: onPrint,
                    ),
                  ),
                )
              : null,
        ),
        const SizedBox(height: 4),
        if (preview.isEmpty)
          SectionCard(child: Text(emptyMessage))
        else
          SectionCard(
            padding: 0,
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: preview.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, indent: 12, endIndent: 12),
              itemBuilder: (context, index) =>
                  itemBuilder(context, preview[index]),
            ),
          ),
      ],
    );
  }
}

class _FullHistoryScreen<T> extends StatelessWidget {
  const _FullHistoryScreen({
    required this.title,
    required this.items,
    required this.itemBuilder,
    this.onPrint,
  });

  final String title;
  final List<T> items;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final Future<void> Function()? onPrint;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: KarniAppBar(
        title: title,
        actions: [
          if (onPrint != null)
            IconButton(
              tooltip: 'Print',
              onPressed: onPrint,
              icon: const Icon(Icons.print_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            SectionCard(
              padding: 0,
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: items.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, indent: 12, endIndent: 12),
                itemBuilder: (context, index) =>
                    itemBuilder(context, items[index]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PriceHistorySection extends StatelessWidget {
  const _PriceHistorySection({
    required this.entries,
    required this.unit,
    required this.productName,
    required this.batchLabel,
    required this.source,
    required this.currentPriceCentavos,
  });

  final List<Map<String, dynamic>> entries;
  final String unit;
  final String productName;
  final String batchLabel;
  final String source;
  final int currentPriceCentavos;

  static DateTime? _asDateTime(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  List<_PriceHistoryEntry> _parsedEntries() {
    final chronological =
        <({int price, String reason, DateTime? changedAt, String? note})>[];
    for (final raw in entries) {
      final price = (raw['pricePerKgCentavos'] as num?)?.toInt();
      if (price == null) continue;
      final reason = (raw['reason'] as String?)?.trim();
      final note = (raw['note'] as String?)?.trim();
      chronological.add((
        price: price,
        reason: reason == null || reason.isEmpty ? 'Price update' : reason,
        changedAt: _asDateTime(raw['changedAt']),
        note: note == null || note.isEmpty ? null : note,
      ));
    }

    final indexed = <({int order, _PriceHistoryEntry entry})>[
      for (var index = 0; index < chronological.length; index++)
        (
          order: index,
          entry: _PriceHistoryEntry(
            pricePerKgCentavos: chronological[index].price,
            reason: chronological[index].reason,
            changedAt: chronological[index].changedAt,
            note: chronological[index].note,
            previousPriceCentavos: index > 0
                ? chronological[index - 1].price
                : null,
          ),
        ),
    ];

    indexed.sort((a, b) {
      final aDate = a.entry.changedAt;
      final bDate = b.entry.changedAt;
      if (aDate != null && bDate != null) {
        final dateComparison = bDate.compareTo(aDate);
        if (dateComparison != 0) return dateComparison;
      } else if (aDate != null || bDate != null) {
        return bDate != null ? 1 : -1;
      }
      return b.order.compareTo(a.order);
    });

    return indexed.map((item) => item.entry).toList();
  }

  @override
  Widget build(BuildContext context) {
    final parsed = _parsedEntries();
    final messenger = ScaffoldMessenger.of(context);
    return _HistoryPreviewSection<_PriceHistoryEntry>(
      title: 'Price Adjustment History',
      emptyMessage: 'No price adjustments have been recorded for this batch.',
      items: parsed,
      itemBuilder: (context, entry) =>
          _PriceHistoryRow(entry: entry, unit: unit),
      onPrint: () async {
        try {
          final receiptEntries = parsed
              .map(
                (entry) => PriceHistoryReceiptEntry(
                  pricePerKgCentavos: entry.pricePerKgCentavos,
                  reason: entry.reason,
                  changedAt: entry.changedAt,
                  note: entry.note,
                  previousPriceCentavos: entry.previousPriceCentavos,
                ),
              )
              .toList();
          final bytes =
              await HistoryReceiptPdfBuilder.buildPriceAdjustmentReceipt(
                productName: productName,
                batchLabel: batchLabel,
                source: source,
                unit: unit,
                currentPriceCentavos: currentPriceCentavos,
                entries: receiptEntries,
              );
          await Printing.layoutPdf(onLayout: (_) async => bytes);
        } catch (error) {
          messenger.showSnackBar(
            SnackBar(content: Text('Could not print price history: $error')),
          );
        }
      },
    );
  }
}

class _PriceHistoryRow extends StatelessWidget {
  const _PriceHistoryRow({required this.entry, required this.unit});

  final _PriceHistoryEntry entry;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final dateText = entry.changedAt == null
        ? 'Date not recorded'
        : DateFormat('MMM d, yyyy · h:mm a').format(entry.changedAt!);
    final subtitle = entry.note == null
        ? dateText
        : '$dateText · ${entry.note}';
    final previous = entry.previousPriceCentavos;
    final delta = previous == null ? null : entry.pricePerKgCentavos - previous;

    return ListTile(
      title: Text(
        entry.reason,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(subtitle),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '${formatPeso(entry.pricePerKgCentavos)} / $unit',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          if (delta != null && delta != 0)
            Text(
              '${delta > 0 ? '+' : '-'}${formatPeso(delta.abs())}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: delta > 0 ? AppColors.paidFg : AppColors.debtFg,
              ),
            ),
        ],
      ),
    );
  }
}

class _EditPriceDialog extends StatefulWidget {
  const _EditPriceDialog({required this.initialPriceCentavos});

  final int initialPriceCentavos;

  @override
  State<_EditPriceDialog> createState() => _EditPriceDialogState();
}

class _EditPriceDialogState extends State<_EditPriceDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: (widget.initialPriceCentavos / 100).toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final parsed = double.tryParse(_controller.text.trim());
    if (parsed == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.pop(context, (parsed * 100).round());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit Price'),
    content: Form(
      key: _formKey,
      child: TextFormField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Selling price per kg',
          prefixText: '₱ ',
        ),
        validator: (value) {
          final parsed = double.tryParse(value?.trim() ?? '');
          return parsed == null || !parsed.isFinite || parsed < 0
              ? 'Enter a valid non-negative price.'
              : null;
        },
        onFieldSubmitted: (_) => _save(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}
