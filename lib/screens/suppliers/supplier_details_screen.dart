import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/supplier.dart';
import 'package:karnisiento/screens/suppliers/add_supplier_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/typed_confirmation_dialog.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class SupplierDetailsScreen extends StatefulWidget {
  const SupplierDetailsScreen({super.key, this.supplierId});
  final String? supplierId;
  @override
  State<SupplierDetailsScreen> createState() => _SupplierDetailsScreenState();
}

class _SupplierDetailsScreenState extends State<SupplierDetailsScreen> {
  late final Stream<List<Supplier>> _suppliers;
  Stream<List<InventoryBatch>>? _lots;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final service = context.read<InventoryService>();
    _suppliers = service.watchSuppliers();
    if (widget.supplierId != null) {
      _lots = service.watchSupplierLots(widget.supplierId!);
    }
  }

  Future<void> _action(Supplier supplier, {required bool delete}) async {
    if (_busy) return;
    final confirmed = await TypedConfirmationDialog.show(
      context,
      title: delete ? 'Permanently delete supplier?' : 'Archive supplier?',
      message: delete
          ? 'This cannot be undone. Suppliers with inventory or live pig records must be archived. Type the supplier name or ID to confirm.'
          : 'The supplier can be restored later. Type the supplier name or ID to confirm.',
      confirmLabel: delete ? 'Delete permanently' : 'Archive',
      acceptedValues: [supplier.name, supplier.id],
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final service = context.read<InventoryService>();
      if (delete) {
        await service.deleteSupplier(supplier.id);
      } else {
        await service.archiveSupplier(supplier.id);
      }
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(delete ? 'Supplier deleted.' : 'Supplier archived.'),
        ),
      );
    } catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              error is StateError
                  ? error.message
                  : 'Could not update supplier. Please try again.',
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
    appBar: const KarniAppBar(title: 'Supplier Details'),
    body: widget.supplierId == null
        ? const EmptyState(
            icon: Icons.store_outlined,
            title: 'Supplier unavailable',
          )
        : StreamBuilder<List<Supplier>>(
            stream: _suppliers,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(child: Text('Could not load supplier.'));
              }
              if (!snapshot.hasData) return const SkeletonList();
              final matches = snapshot.data!.where(
                (s) => s.id == widget.supplierId,
              );
              if (matches.isEmpty) {
                return const EmptyState(
                  icon: Icons.store_outlined,
                  title: 'Supplier unavailable',
                );
              }
              final supplier = matches.first;
              return SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            supplier.name,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          if (supplier.contactInfo?.isNotEmpty == true)
                            Text(supplier.contactInfo!),
                          const StatusPill('Supplier', kind: 'supplier'),
                          Wrap(
                            spacing: 8,
                            children: [
                              TextButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => Navigator.push<bool>(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => AddSupplierScreen(
                                            supplier: supplier,
                                          ),
                                        ),
                                      ),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Edit'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => Navigator.pushNamed(
                        context,
                        AppRoutes.butcheredMeat,
                        arguments: supplier.id,
                      ),
                      icon: const Icon(Icons.local_shipping_outlined),
                      label: const Text('Record Delivery'),
                    ),
                    const SizedBox(height: 16),
                    const SectionHeader(title: 'Delivery History'),
                    StreamBuilder<List<InventoryBatch>>(
                      stream: _lots,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return const Text('Could not load deliveries.');
                        }
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final groups = <String, List<InventoryBatch>>{};
                        for (final lot in snapshot.data!) {
                          groups
                              .putIfAbsent(
                                lot.batchId ?? lot.referenceId ?? lot.id,
                                () => [],
                              )
                              .add(lot);
                        }
                        if (groups.isEmpty) {
                          return const EmptyState(
                            icon: Icons.local_shipping_outlined,
                            title: 'No deliveries yet',
                          );
                        }
                        return Column(
                          children: [
                            for (final entry in groups.entries)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: SectionCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.key,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (entry.value.first.deliveryDate !=
                                              null ||
                                          entry.value.first.createdAt != null)
                                        Text(
                                          DateFormat('MMM d, yyyy').format(
                                            entry.value.first.deliveryDate ??
                                                entry.value.first.createdAt!,
                                          ),
                                        ),
                                      Text(
                                        '${entry.value.length} product entries',
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                    DangerZone(
                      description: 'Archive this supplier for later restoration or permanently delete an unused profile.',
                      children: [
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _action(supplier, delete: false),
                          icon: const Icon(Icons.archive_outlined),
                          label: const Text('Archive Supplier'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.debtFg,
                            side: const BorderSide(color: AppColors.debtFg),
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _action(supplier, delete: true),
                          icon: const Icon(Icons.delete_forever_outlined),
                          label: const Text('Delete Supplier Permanently'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.debtFg,
                            side: const BorderSide(color: AppColors.debtFg),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
  );
}
