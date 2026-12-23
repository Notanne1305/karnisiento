import 'package:flutter/material.dart';
import 'package:karnisiento/models/supplier.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:karnisiento/widgets/supplier_photo.dart';
import 'package:provider/provider.dart';

class SupplierListScreen extends StatefulWidget {
  const SupplierListScreen({super.key});
  @override
  State<SupplierListScreen> createState() => _SupplierListScreenState();
}

class _SupplierListScreenState extends State<SupplierListScreen> {
  late Stream<List<Supplier>> _suppliers;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _suppliers = context.read<InventoryService>().watchSuppliers();
  }

  void _refresh() => setState(() {
    _suppliers = context.read<InventoryService>().watchSuppliers();
  });

  Future<void> _add() async {
    final saved = await Navigator.pushNamed(context, AppRoutes.addSupplier);
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Supplier added.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const KarniAppBar(title: 'Suppliers'),
    floatingActionButton: AddFab(
      tooltip: 'Add supplier',
      heroTag: 'suppliers-add-fab',
      onPressed: _add,
    ),
    floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search suppliers',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Supplier>>(
              stream: _suppliers,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return ErrorState(
                    message: 'Could not load suppliers.',
                    onRetry: _refresh,
                  );
                }
                if (!snapshot.hasData) return const SkeletonList();
                final all = snapshot.data!;
                final filtered = all
                    .where(
                      (supplier) =>
                          supplier.name.toLowerCase().contains(_query) ||
                          (supplier.contactInfo ?? '').toLowerCase().contains(
                            _query,
                          ),
                    )
                    .toList();
                return RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 88),
                    children: [
                      if (filtered.isEmpty)
                        EmptyState(
                          icon: Icons.store_outlined,
                          title: all.isEmpty
                              ? 'No suppliers yet'
                              : 'No matching suppliers',
                          subtitle: all.isEmpty
                              ? 'Add a supplier to record deliveries.'
                              : 'Try a different search.',
                          actionLabel: all.isEmpty ? 'Add Supplier' : null,
                          onAction: all.isEmpty ? _add : null,
                        )
                      else
                        for (final supplier in filtered)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: SectionCard(
                              onTap: () => Navigator.pushNamed(
                                context,
                                AppRoutes.supplierDetails,
                                arguments: supplier.id,
                              ),
                              child: Row(
                                children: [
                                  SupplierPhoto(photoUrl: supplier.photoUrl, size: 44),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          supplier.name,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                        if (supplier.contactInfo?.isNotEmpty ==
                                            true)
                                          Text(supplier.contactInfo!),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right),
                                ],
                              ),
                            ),
                          ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
