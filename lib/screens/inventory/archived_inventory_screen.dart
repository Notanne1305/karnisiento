import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/inventory/archived_batch_details_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/batch_photo_thumbnail.dart';
import 'package:karnisiento/widgets/typed_confirmation_dialog.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

enum ArchivedInventorySection { all, products, batches }

class ArchivedInventoryScreen extends StatefulWidget {
  const ArchivedInventoryScreen({
    super.key,
    this.section = ArchivedInventorySection.all,
  });
  final ArchivedInventorySection section;

  @override
  State<ArchivedInventoryScreen> createState() =>
      _ArchivedInventoryScreenState();
}

class _ArchivedInventoryScreenState extends State<ArchivedInventoryScreen> {
  late final InventoryService _service;
  late final Stream<List<Product>> _activeProducts;
  late final Stream<List<Product>> _archivedProducts;
  late final Stream<List<InventoryBatch>> _archivedBatches;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _service = context.read<InventoryService>();
    _activeProducts = _service.watchActiveProducts();
    _archivedProducts = _service.watchArchivedProducts();
    _archivedBatches = _service.watchArchivedBatches();
  }

  Future<void> _perform(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on FirebaseException catch (error) {
      _showMessage('Could not update archive: ${error.message ?? error.code}');
    } on StateError catch (error) {
      _showMessage(error.message);
    } on ArgumentError catch (error) {
      _showMessage(error.message?.toString() ?? 'The value is invalid.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteProduct(Product product) async {
    final confirmed = await TypedConfirmationDialog.show(
      context,
      title: 'Permanently delete product?',
      message: 'This cannot be undone. Type the product name or ID to confirm.',
      confirmLabel: 'Delete permanently',
      acceptedValues: [product.name, product.id],
    );
    if (!confirmed || !mounted) return;
    await _perform(() async {
      await _service.deleteProduct(product.id);
      _showMessage('Product permanently deleted.');
    });
  }

  void _showMessage(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: KarniAppBar(
      title: switch (widget.section) {
        ArchivedInventorySection.products => 'Archived Products',
        ArchivedInventorySection.batches => 'Archived Inventory',
        ArchivedInventorySection.all => 'Archived Inventory',
      },
    ),
    body: SafeArea(
      child: StreamBuilder<List<Product>>(
        stream: _archivedProducts,
        builder: (context, archivedProductsSnapshot) {
          if (archivedProductsSnapshot.hasError) {
            return _ArchiveError(message: '${archivedProductsSnapshot.error}');
          }
          if (!archivedProductsSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return StreamBuilder<List<Product>>(
            stream: _activeProducts,
            builder: (context, activeProductsSnapshot) {
              if (activeProductsSnapshot.hasError) {
                return _ArchiveError(
                  message: '${activeProductsSnapshot.error}',
                );
              }
              if (!activeProductsSnapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final products = {
                for (final product in activeProductsSnapshot.data!)
                  product.id: product,
                for (final product in archivedProductsSnapshot.data!)
                  product.id: product,
              };
              return StreamBuilder<List<InventoryBatch>>(
                stream: _archivedBatches,
                builder: (context, batchesSnapshot) {
                  if (batchesSnapshot.hasError) {
                    return _ArchiveError(message: '${batchesSnapshot.error}');
                  }
                  if (!batchesSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final archivedProducts = archivedProductsSnapshot.data!;
                  final archivedBatches = batchesSnapshot.data!;
                  final groups = <String, List<InventoryBatch>>{};
                  for (final batch in archivedBatches) {
                    final code = batch.batchId ?? batch.referenceId ?? batch.id;
                    groups.putIfAbsent(code, () => []).add(batch);
                  }
                  final showProducts =
                      widget.section != ArchivedInventorySection.batches;
                  final showBatches =
                      widget.section != ArchivedInventorySection.products;
                  if ((!showProducts || archivedProducts.isEmpty) &&
                      (!showBatches || archivedBatches.isEmpty)) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'There are no archived items in this section.',
                        ),
                      ),
                    );
                  }
                  return ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      if (showProducts && archivedProducts.isNotEmpty) ...[
                        const SectionHeader(title: 'Archived Products'),
                        const SizedBox(height: 8),
                        ...archivedProducts.map(_productTile),
                        const SizedBox(height: 12),
                      ],
                      if (showBatches && archivedBatches.isNotEmpty) ...[
                        const SectionHeader(title: 'Archived Batches'),
                        const SizedBox(height: 8),
                        for (final entry in groups.entries)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: SectionCard(
                              padding: 0,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ArchivedBatchDetailsScreen(
                                    batchCode: entry.key,
                                    products: products,
                                  ),
                                ),
                              ),
                              child: ListTile(
                                leading: _ArchivedBatchPhoto(
                                  key: ValueKey(entry.key),
                                  batchCode: entry.key,
                                  entries: entry.value,
                                ),
                                title: Text('Batch ${entry.key}'),
                                subtitle: Text(
                                  '${entry.value.length} archived product entries',
                                ),
                                trailing: const Icon(Icons.chevron_right),
                              ),
                            ),
                          ),
                      ],
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    ),
  );

  Widget _productTile(Product product) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: SectionCard(
      padding: 0,
      child: ListTile(
        leading: ProductPhoto(
          photoUrl: product.photoUrl,
          name: product.name,
          size: 44,
        ),
        title: Text(product.name),
        subtitle: Text('Product ID: ${product.id}'),
        trailing: _busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : PopupMenuButton<String>(
                tooltip: 'Product archive actions',
                iconColor: AppColors.debtFg,
                onSelected: (action) {
                  if (action == 'restore') {
                    _perform(() async {
                      await _service.restoreProduct(product.id);
                      _showMessage('Product restored.');
                    });
                  } else {
                    _deleteProduct(product);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'restore',
                    child: ListTile(
                      leading: Icon(Icons.unarchive_outlined),
                      title: Text('Restore'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      leading: Icon(
                        Icons.delete_forever_outlined,
                        color: AppColors.debtFg,
                      ),
                      title: Text(
                        'Delete permanently',
                        style: TextStyle(color: AppColors.debtFg),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    ),
  );
}

class _ArchivedBatchPhoto extends StatefulWidget {
  const _ArchivedBatchPhoto({
    super.key,
    required this.batchCode,
    required this.entries,
  });

  final String batchCode;
  final List<InventoryBatch> entries;

  @override
  State<_ArchivedBatchPhoto> createState() => _ArchivedBatchPhotoState();
}

class _ArchivedBatchPhotoState extends State<_ArchivedBatchPhoto> {
  late final Stream<String?> _registrationPhoto = context
      .read<InventoryService>()
      .watchLivePigBatchPhoto(widget.batchCode);

  @override
  Widget build(BuildContext context) {
    for (final entry in widget.entries) {
      final url = entry.photoUrl?.trim();
      if (url != null && url.isNotEmpty) {
        return BatchPhotoThumbnail(photoUrl: url);
      }
    }
    const placeholder = Icon(
      Icons.inventory_2_outlined,
      color: AppColors.primary,
    );
    if (!widget.entries.any(
      (entry) => entry.source.trim().toLowerCase() == 'own slaughter',
    )) {
      return placeholder;
    }
    return StreamBuilder<String?>(
      stream: _registrationPhoto,
      builder: (context, snapshot) {
        final url = snapshot.data?.trim();
        return url != null && url.isNotEmpty
            ? BatchPhotoThumbnail(photoUrl: url)
            : placeholder;
      },
    );
  }
}

class _ArchiveError extends StatelessWidget {
  const _ArchiveError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        'Could not load archived inventory: $message',
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.debtFg),
      ),
    ),
  );
}
