import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/screens/inventory/inventory_batch_details_screen.dart';
import 'package:karnisiento/screens/inventory/product_stock_details_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/services/inventory_stock_provider.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/inventory_view_cards.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class InventoryScreen extends StatelessWidget {
  const InventoryScreen({
    super.key,
    this.embedded = false,
    this.initialFilter,
    this.filterVersion = 0,
    this.arguments,
  });
  final bool embedded;
  final String? initialFilter;
  final int filterVersion;
  final InventoryArguments? arguments;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) =>
        InventoryStockProvider(context.read<InventoryService>()),
    child: _InventoryContent(config: this),
  );
}

class _InventoryContent extends StatefulWidget {
  const _InventoryContent({required this.config});
  final InventoryScreen config;
  @override
  State<_InventoryContent> createState() => _InventoryContentState();
}

class _InventoryContentState extends State<_InventoryContent> {
  late InventoryView view;
  late String filter;
  final search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _applyArguments();
    if (view == InventoryView.batches) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<InventoryStockProvider>().loadBatches();
      });
    }
  }

  void _applyArguments() {
    final config = widget.config;
    final requested = config.arguments?.filter ?? config.initialFilter ?? 'All';
    view =
        config.arguments?.view ??
        (requested == 'Pending' ? InventoryView.batches : InventoryView.stock);
    filter = requested;
  }

  @override
  void didUpdateWidget(covariant _InventoryContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.config.filterVersion != oldWidget.config.filterVersion ||
        widget.config.arguments != oldWidget.config.arguments) {
      search.clear();
      _applyArguments();
      if (view == InventoryView.batches) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) context.read<InventoryStockProvider>().loadBatches();
        });
      }
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void switchView(InventoryView next) {
    setState(() {
      view = next;
      filter = 'All';
    });
    if (next == InventoryView.batches) {
      context.read<InventoryStockProvider>().loadBatches();
    }
  }

  Widget stockList(InventoryStockData state) {
    final query = search.text.trim().toLowerCase();
    final all = state.items;
    final items = all.where((item) {
      if (!item.product.name.toLowerCase().contains(query)) return false;
      return switch (filter) {
        'Low stock' => item.status == StockStatus.low,
        'Out of stock' => item.status == StockStatus.out,
        'Own Slaughter' => item.lots.any(
          (lot) => lot.source.toLowerCase().contains('slaughter'),
        ),
        'Supplier' => item.lots.any(
          (lot) => lot.source.toLowerCase().contains('supplier'),
        ),
        _ => true,
      };
    }).toList();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 88),
      children: [
        if (state.isFromCache) const OfflineBanner(),
        if (all.isEmpty)
          EmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'Add your first stock',
            actionLabel: 'Add Inventory',
            onAction: () => _showAddMenu(context),
          )
        else if (items.isEmpty)
          const EmptyState(
            icon: Icons.search_off,
            title: 'No matching products',
            subtitle: 'Try another search or filter.',
          )
        else
          for (final item in items)
            InventoryStockCard(
              item: item,
              suppliers: state.suppliers,
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => ProductStockDetailsScreen(
                    productId: item.product.id,
                    stockProvider: context.read<InventoryStockProvider>(),
                  ),
                ),
              ),
            ),
      ],
    );
  }

  Widget batchList(InventoryStockProvider provider) {
    final query = search.text.trim().toLowerCase();
    final pending = (provider.pending ?? const <LivePigRegistration>[])
        .where((draft) => draft.batchCode.toLowerCase().contains(query))
        .toList();
    final groups = <String, List<InventoryBatch>>{};
    if (filter != 'Pending') {
      for (final lot in provider.batches ?? const <InventoryBatch>[]) {
        final code = lot.batchId ?? lot.referenceId ?? lot.id;
        groups.putIfAbsent(code, () => []).add(lot);
      }
    }
    for (final lots in groups.values) {
      lots.sort(compareStockLots);
    }
    final entries = groups.entries.where((entry) {
      final depleted = isDepletedBatch(entry.value);
      if (filter == 'Depleted') {
        if (!depleted) return false;
      } else if (depleted) {
        return false;
      }
      final source = entry.value.first.source.toLowerCase();
      if (filter == 'Own Slaughter' && !source.contains('slaughter')) {
        return false;
      }
      if (filter == 'Supplier' && !source.contains('supplier')) return false;
      return entry.key.toLowerCase().contains(query) ||
          source.contains(query) ||
          entry.value.any(
            (lot) => (provider.products[lot.productId]?.name ?? '')
                .toLowerCase()
                .contains(query),
          );
    }).toList()..sort((a, b) => compareStockLots(a.value.first, b.value.first));
    final showPending =
        (filter == 'All' || filter == 'Pending') && pending.isNotEmpty;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 88),
      children: [
        if (provider.isFromCache) const OfflineBanner(),
        if (showPending) ...[
          const SectionHeader(title: 'Pending live pig batches'),
          ...pending.map(_pendingRegistrationTile),
        ],
        for (final entry in entries)
          InventoryBatchCard(
            code: entry.key,
            lots: entry.value,
            products: provider.products,
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => InventoryBatchDetailsScreen(
                  batchId: entry.key,
                  batches: entry.value,
                  products: provider.products,
                  oldestStockDate: stockLotDate(entry.value.first),
                ),
              ),
            ),
          ),
        if (!showPending && entries.isEmpty)
          const EmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'No matching batches',
            subtitle: 'Try another search or filter.',
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<InventoryStockProvider>();
    final state = provider.state;
    final stock = view == InventoryView.stock;
    final filters = stock
        ? ['All', 'Low stock', 'Out of stock', 'Own Slaughter', 'Supplier']
        : ['All', 'Pending', 'Own Slaughter', 'Supplier', 'Depleted'];
    final error = stock
        ? (state is InventoryStockError ? state.error : null)
        : provider.batchError ?? provider.error;
    final loading = stock
        ? state is InventoryStockLoading
        : provider.batchesLoading;
    return Scaffold(
      appBar: widget.config.embedded
          ? null
          : const KarniAppBar(title: 'Inventory'),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: SegmentedButton<InventoryView>(
                expandedInsets: EdgeInsets.zero,
                showSelectedIcon: false,
                style: ButtonStyle(
                  backgroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.selected)
                        ? AppColors.primary
                        : AppColors.surface,
                  ),
                  foregroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.selected)
                        ? AppColors.onPrimary
                        : AppColors.text,
                  ),
                  iconColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.selected)
                        ? AppColors.onPrimary
                        : AppColors.textMuted,
                  ),
                  side: const WidgetStatePropertyAll(
                    BorderSide(color: AppColors.border),
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                  ),
                  minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  textStyle: const WidgetStatePropertyAll(
                    TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: InventoryView.stock,
                    icon: Icon(Icons.inventory_2_outlined),
                    label: Text('Stock'),
                  ),
                  ButtonSegment(
                    value: InventoryView.batches,
                    icon: Icon(Icons.layers_outlined),
                    label: Text('Batches'),
                  ),
                ],
                selected: {view},
                onSelectionChanged: (value) => switchView(value.first),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: TextField(
                controller: search,
                decoration: InputDecoration(
                  hintText: stock ? 'Search products' : 'Search batches',
                  prefixIcon: const Icon(Icons.search),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  for (final name in filters)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(name),
                        selected: filter == name,
                        selectedColor: AppColors.primary,
                        labelStyle: TextStyle(
                          color: filter == name
                              ? AppColors.onPrimary
                              : AppColors.text,
                          fontWeight: FontWeight.w700,
                        ),
                        onSelected: (_) => setState(() => filter = name),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: error != null
                  ? ErrorState(message: '$error', onRetry: provider.refresh)
                  : loading
                  ? const SkeletonList()
                  : RefreshIndicator(
                      onRefresh: () async {
                        provider.refresh();
                      },
                      child: stock && state is InventoryStockData
                          ? stockList(state)
                          : batchList(provider),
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
            leading: const BatchSourceThumbnail(
              ownSlaughter: true,
              size: 48,
            ),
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
                fallbackIcon: Icons.kitchen_rounded,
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
