import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/batch_photo_thumbnail.dart';
import 'package:karnisiento/widgets/typed_confirmation_dialog.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class ArchivedBatchDetailsScreen extends StatefulWidget {
  const ArchivedBatchDetailsScreen({
    super.key,
    required this.batchCode,
    required this.products,
  });
  final String batchCode;
  final Map<String, Product> products;

  @override
  State<ArchivedBatchDetailsScreen> createState() =>
      _ArchivedBatchDetailsScreenState();
}

class _ArchivedBatchDetailsScreenState
    extends State<ArchivedBatchDetailsScreen> {
  late final Stream<List<InventoryBatch>> _batches;
  late final InventoryService _service;
  bool _busy = false;

  Widget _batchHeader(List<InventoryBatch> entries) {
    final first = entries.first;
    String? photo;
    DateTime? date;
    for (final entry in entries) {
      if (photo == null && entry.photoUrl?.isNotEmpty == true) {
        photo = entry.photoUrl;
      }
      final received = entry.createdAt ?? entry.deliveryDate;
      if (received != null && (date == null || received.isBefore(date))) {
        date = received;
      }
    }
    Widget header(String? url) => SectionCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  first.source,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  date == null
                      ? 'Date not recorded'
                      : 'Received ${DateFormat('MMM d, yyyy').format(date)}',
                  style: const TextStyle(color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          if (url != null && url.isNotEmpty) ...[
            const SizedBox(width: 12),
            BatchPhotoThumbnail(photoUrl: url),
          ],
        ],
      ),
    );
    if (photo != null || first.source.toLowerCase() != 'own slaughter') {
      return header(photo);
    }
    return StreamBuilder<String?>(
      stream: _registrationPhoto,
      builder: (context, snapshot) => header(snapshot.data),
    );
  }

  Stream<String?>? _registrationPhoto;

  @override
  void initState() {
    super.initState();
    _service = context.read<InventoryService>();
    _batches = _service.watchBatchGroup(widget.batchCode);
    _registrationPhoto = _service.watchLivePigBatchPhoto(widget.batchCode);
  }

  Future<void> _perform(String action, [InventoryBatch? entry]) async {
    final deleting = action == 'delete';
    final restoring = action == 'restore';
    final target = entry == null ? 'batch' : 'product entry';
    if (deleting || !restoring) {
      final confirmed = await TypedConfirmationDialog.show(
        context,
        title: deleting ? 'Permanently delete $target?' : 'Archive $target?',
        message: deleting
            ? 'This cannot be undone. Entries with sales or stock history cannot be deleted. Type the code or ID to confirm.'
            : 'This product entry will be moved to the archive. Type its ID to confirm.',
        confirmLabel: deleting ? 'Delete permanently' : 'Archive',
        acceptedValues: [entry?.id ?? widget.batchCode],
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      if (entry == null) {
        if (deleting) {
          await _service.deleteArchivedBatchGroup(widget.batchCode);
        } else if (restoring) {
          await _service.restoreBatchGroup(widget.batchCode);
        }
      } else if (deleting) {
        await _service.deleteBatch(entry.id);
      } else if (restoring) {
        await _service.restoreBatch(entry.id);
      } else {
        await _service.archiveBatch(entry.id);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            deleting
                ? 'Deleted permanently.'
                : restoring
                ? 'Restored.'
                : 'Archived.',
          ),
        ),
      );
      if (entry == null) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is StateError
                  ? error.message
                  : 'Could not update the batch.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: KarniAppBar(title: 'Batch ${widget.batchCode}'),
    body: StreamBuilder<List<InventoryBatch>>(
      stream: _batches,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load batch.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final entries = snapshot.data!;
        if (entries.isEmpty) {
          return const Center(child: Text('Batch not found.'));
        }
        final hasActive = entries.any((entry) => !entry.isArchived);
        final hasArchived = entries.any((entry) => entry.isArchived);
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            _batchHeader(entries),
            const SizedBox(height: 16),
            const SectionHeader(title: 'Products in this batch'),
            const SizedBox(height: 10),
            for (final entry in entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ProductListTile(
                        photoUrl: widget.products[entry.productId]?.photoUrl,
                        name:
                            widget.products[entry.productId]?.name ??
                            'Unknown product',
                        subtitle:
                            '${entry.remainingQuantity} ${entry.unit} remaining · ${entry.isArchived ? 'Archived' : 'Active'}',
                        trailingTop: Text(
                          '${formatPeso(entry.pricePerKgCentavos ?? widget.products[entry.productId]?.pricePerKgCentavos ?? 0)} / kg',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          TextButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _perform(
                                    entry.isArchived ? 'restore' : 'archive',
                                    entry,
                                  ),
                            icon: Icon(
                              entry.isArchived
                                  ? Icons.unarchive_outlined
                                  : Icons.archive_outlined,
                            ),
                            label: Text(
                              entry.isArchived ? 'Restore' : 'Archive',
                            ),
                          ),
                          if (entry.isArchived)
                            TextButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _perform('delete', entry),
                              icon: const Icon(
                                Icons.delete_forever_outlined,
                                color: AppColors.debtFg,
                              ),
                              label: const Text(
                                'Delete permanently',
                                style: TextStyle(color: AppColors.debtFg),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            if (hasArchived) ...[
              const SizedBox(height: 12),
              DangerZone(
                description: hasActive
                    ? 'This batch has active and archived entries. Restore archived entries or archive the active entries before deleting the whole batch.'
                    : 'Restore this batch or permanently delete it if it has no sales or stock history.',
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _perform('restore'),
                    icon: const Icon(Icons.unarchive_outlined),
                    label: const Text('Restore Archived Entries'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy || hasActive
                        ? null
                        : () => _perform('delete'),
                    icon: const Icon(Icons.delete_forever_outlined),
                    label: const Text('Delete Batch Permanently'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.debtFg,
                      side: const BorderSide(color: AppColors.debtFg),
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    ),
  );
}
