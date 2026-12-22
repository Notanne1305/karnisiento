import 'dart:async';

import 'package:flutter/material.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/inventory/inventory_batch_details_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({
    super.key,
    this.embedded = false,
    this.initialFilter,
    this.filterVersion = 0,
  });

  final bool embedded;
  final String? initialFilter;
  final int filterVersion;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  late String filter;
  final search = TextEditingController();
  late final Stream<List<Product>> _productsStream;
  late final Stream<List<InventoryBatch>> _batchesStream;
  late final Stream<List<LivePigRegistration>> _pendingRegistrationsStream;

  @override
  void initState() {
    super.initState();
    filter = widget.initialFilter ?? 'All';
    final service = context.read<InventoryService>();
    _productsStream = service.watchActiveProducts();
    _batchesStream = service.watchActiveBatches();
    _pendingRegistrationsStream = service.watchPendingLivePigRegistrations();
  }

  @override
  void didUpdateWidget(covariant InventoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.filterVersion != oldWidget.filterVersion &&
        widget.initialFilter != null) {
      filter = widget.initialFilter!;
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Widget _buildInventoryContent(List<LivePigRegistration> pending) {
    if (filter == 'Pending') return _inventoryList(pending, stockContent: null);
    return StreamBuilder<List<Product>>(
      stream: _productsStream,
      builder: (context, productSnapshot) {
        if (productSnapshot.hasError) {
          return _inventoryList(
            pending,
            stockContent: _InventoryMessage(
              icon: Icons.error_outline,
              message: 'Could not load products: ${productSnapshot.error}',
            ),
          );
        }
        if (!productSnapshot.hasData) {
          return _inventoryList(
            pending,
            stockContent: const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        return StreamBuilder<List<InventoryBatch>>(
          stream: _batchesStream,
          builder: (context, batchSnapshot) {
            if (batchSnapshot.hasError) {
              return _inventoryList(
                pending,
                stockContent: _InventoryMessage(
                  icon: Icons.error_outline,
                  message: 'Could not load stock: ${batchSnapshot.error}',
                ),
              );
            }
            if (!batchSnapshot.hasData) {
              return _inventoryList(
                pending,
                stockContent: const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
              );
            }

            final products = {
              for (final product in productSnapshot.data!) product.id: product,
            };
            final entries =
                batchSnapshot.data!
                    .where(
                      (batch) =>
                          batch.remainingQuantity > 0 &&
                          products.containsKey(batch.productId),
                    )
                    .where(
                      (batch) =>
                          filter == 'All' ||
                          batch.source.toLowerCase().contains(
                            filter == 'Supplier' ? 'supplier' : 'slaughter',
                          ),
                    )
                    .toList()
                  ..sort((a, b) => a.productId.compareTo(b.productId));
            final query = search.text.trim().toLowerCase();
            final groups = _groupInventoryBatches(entries, products)
                .where(
                  (group) =>
                      query.isEmpty ||
                      group.batches.any(
                        (batch) => products[batch.productId]!.name
                            .toLowerCase()
                            .contains(query),
                      ),
                )
                .toList();
            final stockContent = groups.isEmpty
                ? const _InventoryMessage(
                    icon: Icons.inventory_2_outlined,
                    message: 'No inventory batches match this view.',
                  )
                : Column(
                    children: groups.map((group) {
                      final firstBatch = group.batches.first;
                      final product = products[firstBatch.productId];
                      final batchPhotoUrl = firstBatch.photoUrl;
                      return _InventoryBatchGroupTile(
                        group: group,
                        productPhotoUrl:
                            batchPhotoUrl != null && batchPhotoUrl.isNotEmpty
                            ? batchPhotoUrl
                            : product?.photoUrl,
                        productName: product?.name,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => InventoryBatchDetailsScreen(
                              batchId: group.id,
                              batches: group.batches,
                              products: products,
                              oldestStockDate: group.oldestStockDate,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
            return _inventoryList(pending, stockContent: stockContent);
          },
        );
      },
    );
  }

  Widget _inventoryList(
    List<LivePigRegistration> pending, {
    required Widget? stockContent,
  }) {
    final showPending = filter == 'All' || filter == 'Pending';
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 90),
      children: [
        if (showPending) ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Pending live pig batches',
              style: TextStyle(
                color: AppColors.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (pending.isEmpty)
            const SectionCard(child: Text('No pending live pig batches.'))
          else
            ...pending.map(_pendingRegistrationTile),
        ],
        if (stockContent != null) ...[
          const Padding(
            padding: EdgeInsets.only(top: 8, bottom: 8),
            child: Text(
              'Inventory batches',
              style: TextStyle(
                color: AppColors.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          stockContent,
        ],
      ],
    );
  }

  Widget _pendingRegistrationTile(LivePigRegistration registration) {
    final inventoryService = context.read<InventoryService>();
    return Padding(
      key: ValueKey(registration.id),
      padding: const EdgeInsets.only(bottom: 10),
      child: Dismissible(
        key: ValueKey('pending:${registration.id}'),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            color: AppColors.debtBg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.delete_outline, color: AppColors.debtFg),
        ),
        onDismissed: (_) {
          final messenger = ScaffoldMessenger.of(context);
          unawaited(
            inventoryService
                .deleteLivePigRegistrationDraft(registration.id)
                .catchError((Object error) {
                  messenger.showSnackBar(
                    SnackBar(content: Text('Could not delete draft: $error')),
                  );
                }),
          );
          messenger.showSnackBar(
            SnackBar(
              content: Text('Deleted ${registration.batchCode}.'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  unawaited(
                    inventoryService
                        .restoreLivePigRegistrationDraft(
                          registration.id,
                          registration.toMap(),
                        )
                        .catchError((Object error) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text('Could not restore draft: $error'),
                            ),
                          );
                        }),
                  );
                },
              ),
            ),
          );
        },
        child: SectionCard(
          padding: 0,
          child: ListTile(
            title: Text(
              registration.batchCode,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              'Step ${registration.currentStep} · '
              '${DateFormat('MMM d, yyyy').format(registration.purchaseDate)}',
            ),
            trailing: const StatusPill('Pending', kind: 'partial'),
            onTap: () => Navigator.pushNamed(
              context,
              AppRoutes.livePig,
              arguments: registration,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.embedded ? null : const KarniAppBar(title: 'Inventory'),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: TextField(
                controller: search,
                decoration: const InputDecoration(
                  hintText: 'Search products',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: ['All', 'Pending', 'Own Slaughter', 'Supplier'].map((
                  name,
                ) {
                  final selected = filter == name;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(name),
                      selected: selected,
                      selectedColor: AppColors.primary,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : AppColors.text,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) => setState(() => filter = name),
                    ),
                  );
                }).toList(),
              ),
            ),
            Expanded(
              child: StreamBuilder<List<LivePigRegistration>>(
                stream: _pendingRegistrationsStream,
                builder: (context, pendingSnapshot) {
                  if (pendingSnapshot.hasError) {
                    return _InventoryMessage(
                      icon: Icons.error_outline,
                      message:
                          'Could not load pending batches: ${pendingSnapshot.error}',
                    );
                  }
                  if (!pendingSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return _buildInventoryContent(pendingSnapshot.data!);
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: AddFab(
        tooltip: 'Add inventory',
        heroTag: 'inventory-add-fab',
        onPressed: () => _showAddMenu(context),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }

  void _showAddMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.page),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Add New Inventory',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.onPrimary,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Choose the source of your incoming pork stock to keep batches and costs traceable.',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppColors.onPrimaryMuted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.page),
              StockSourceCard(
                assetPath: 'assets/live_pig.png',
                fallbackIcon: Icons.pets_rounded,
                title: 'Live Pig (Own Slaughter)',
                subtitle: 'Record live-pig purchase, slaughter expenses, meat-cut yields, and prices.',
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.pushNamed(context, AppRoutes.livePig);
                },
              ),
              const SizedBox(height: AppSpacing.md),
              StockSourceCard(
                assetPath: 'assets/butchered_pig.png',
                fallbackIcon: Icons.local_shipping_outlined,
                title: 'Already Butchered (Supplier)',
                subtitle: 'Record ready-to-sell pork cuts delivered by external farms or wholesalers.',
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.pushNamed(context, AppRoutes.butcheredMeat);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

List<_InventoryBatchGroup> _groupInventoryBatches(
  List<InventoryBatch> batches,
  Map<String, Product> products,
) {
  final batchesById = <String, List<InventoryBatch>>{};
  for (final batch in batches) {
    final batchId = batch.batchId ?? batch.referenceId ?? batch.id;
    batchesById.putIfAbsent(batchId, () => []).add(batch);
  }

  final groups =
      batchesById.entries.map((entry) {
        final groupBatches = entry.value
          ..sort((a, b) {
            final productComparison = products[a.productId]!.name.compareTo(
              products[b.productId]!.name,
            );
            if (productComparison != 0) return productComparison;
            return _stockDate(a).compareTo(_stockDate(b));
          });
        final datedBatches =
            groupBatches
                .where(
                  (batch) =>
                      batch.createdAt != null || batch.deliveryDate != null,
                )
                .toList()
              ..sort((a, b) => _stockDate(a).compareTo(_stockDate(b)));
        return _InventoryBatchGroup(
          id: entry.key,
          batches: groupBatches,
          oldestStockDate: datedBatches.isEmpty
              ? null
              : _stockDate(datedBatches.first),
        );
      }).toList()..sort((a, b) {
        final dateComparison = _stockDateForGroup(a)
            .compareTo(_stockDateForGroup(b));
        return dateComparison != 0 ? dateComparison : a.id.compareTo(b.id);
      });
  return groups;
}

DateTime _stockDate(InventoryBatch batch) =>
    batch.createdAt ??
    batch.deliveryDate ??
    DateTime.fromMillisecondsSinceEpoch(0);

DateTime _stockDateForGroup(_InventoryBatchGroup group) =>
    group.oldestStockDate ?? DateTime.fromMillisecondsSinceEpoch(0);

class _InventoryBatchGroup {
  const _InventoryBatchGroup({
    required this.id,
    required this.batches,
    required this.oldestStockDate,
  });

  final String id;
  final List<InventoryBatch> batches;
  final DateTime? oldestStockDate;
}

class _InventoryBatchGroupTile extends StatelessWidget {
  const _InventoryBatchGroupTile({
    required this.group,
    required this.onTap,
    this.productPhotoUrl,
    this.productName,
  });

  final _InventoryBatchGroup group;
  final VoidCallback onTap;
  final String? productPhotoUrl;
  final String? productName;

  @override
  Widget build(BuildContext context) {
    final firstBatch = group.batches.first;
    final date = group.oldestStockDate;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SectionCard(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ProductPhoto(
                  photoUrl: productPhotoUrl,
                  name: productName ?? '',
                  size: 44,
                  radius: 10,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Batch ${group.id}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${firstBatch.source} · '
                        '${date == null ? 'Date not recorded' : DateFormat('MMM d, yyyy').format(date)}',
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.textMuted),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InventoryMessage extends StatelessWidget {
  const _InventoryMessage({required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, color: AppColors.textMuted),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}
