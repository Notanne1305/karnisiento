import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/models/supplier.dart';
import 'package:karnisiento/screens/suppliers/add_supplier_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/typed_confirmation_dialog.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:karnisiento/widgets/supplier_photo.dart';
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
  late final Stream<List<LivePigRegistration>> _livePigs;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final service = context.read<InventoryService>();
    _suppliers = service.watchSuppliers();
    _livePigs = service.watchLivePigRegistrations();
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
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SupplierPhoto(photoUrl: supplier.photoUrl, size: 88),
                          const SizedBox(height: 12),
                          Text(supplier.name, textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                          TextButton.icon(
                            onPressed: _busy ? null : () => Navigator.push<bool>(
                              context,
                              MaterialPageRoute(builder: (_) => AddSupplierScreen(supplier: supplier)),
                            ),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Edit supplier'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Supplier information', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                          const Divider(height: 24),
                          _SupplierInfoRow('Mobile number', supplier.contactInfo ?? ''),
                          _SupplierInfoRow('Address', supplier.address),
                          _SupplierInfoRow('Notes', supplier.notes),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => Navigator.pushNamed(
                        context,
                        AppRoutes.addInventory,
                        arguments: supplier.id,
                      ),
                      icon: const Icon(Icons.inventory_2_outlined),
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
                        return StreamBuilder<List<LivePigRegistration>>(
                          stream: _livePigs,
                          builder: (context, pigSnapshot) {
                            if (pigSnapshot.hasError) return const Text('Could not load live pig records.');
                            if (!pigSnapshot.hasData) return const Center(child: CircularProgressIndicator());
                            final groups = <String, List<InventoryBatch>>{};
                            for (final lot in snapshot.data!) {
                              groups.putIfAbsent(lot.batchId ?? lot.referenceId ?? lot.id, () => []).add(lot);
                            }
                            final records = <_SupplierHistoryItem>[
                              for (final entry in groups.entries)
                                _SupplierHistoryItem(
                                  code: entry.key,
                                  type: 'Already Butchered',
                                  date: entry.value.first.deliveryDate ?? entry.value.first.createdAt,
                                  detail: '${entry.value.length} product entries',
                                ),
                              for (final pig in pigSnapshot.data!.where((item) => item.supplierId == supplier.id))
                                _SupplierHistoryItem(
                                  code: pig.batchCode,
                                  type: 'Live Pig',
                                  date: pig.purchaseDate,
                                  detail: '${pig.liveWeightKg.toStringAsFixed(1)} kg · ${pig.status}',
                                ),
                            ]..sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
                            if (records.isEmpty) {
                              return const EmptyState(icon: Icons.inventory_2_outlined, title: 'No deliveries yet');
                            }
                            return Column(
                              children: [
                                for (final record in records)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: SectionCard(
                                      child: Row(
                                        children: [
                                          Image.asset(
                                            record.type == 'Live Pig'
                                                ? 'assets/live_pig.png'
                                                : 'assets/butchered_pig.png',
                                            width: 42,
                                            height: 42,
                                            fit: BoxFit.contain,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(record.type, style: const TextStyle(fontWeight: FontWeight.w800)),
                                              Text(record.code),
                                              Text(record.detail, style: const TextStyle(color: AppColors.textMuted)),
                                            ],
                                          )),
                                          if (record.date != null)
                                            Text(DateFormat('MMM d, yyyy').format(record.date!), style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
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

class _SupplierInfoRow extends StatelessWidget {
  const _SupplierInfoRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        const SizedBox(height: 2),
        Text(value.trim().isEmpty ? 'Not provided' : value),
      ],
    ),
  );
}

class _SupplierHistoryItem {
  const _SupplierHistoryItem({
    required this.code,
    required this.type,
    required this.date,
    required this.detail,
  });

  final String code;
  final String type;
  final DateTime? date;
  final String detail;
}
