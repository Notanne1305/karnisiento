import 'package:flutter/material.dart';
import 'package:karnisiento/models/supplier.dart';
import 'package:karnisiento/screens/customers/archived_customers_screen.dart';
import 'package:karnisiento/screens/inventory/archived_inventory_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class ArchivedScreen extends StatelessWidget {
  const ArchivedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sections =
        <({String title, String description, IconData icon, Widget page})>[
          (
            title: 'Customers',
            description: 'Archived customer profiles',
            icon: Icons.people_outline,
            page: const ArchivedCustomersScreen(),
          ),
          (
            title: 'Inventory',
            description: 'Archived inventory batches',
            icon: Icons.inventory_2_outlined,
            page: const ArchivedInventoryScreen(
              section: ArchivedInventorySection.batches,
            ),
          ),
          (
            title: 'Products',
            description: 'Archived catalog products',
            icon: Icons.category_outlined,
            page: const ArchivedInventoryScreen(
              section: ArchivedInventorySection.products,
            ),
          ),
          (
            title: 'Suppliers',
            description: 'Archived supplier profiles',
            icon: Icons.store_outlined,
            page: const _ArchivedSuppliersScreen(),
          ),
        ];
    return Scaffold(
      appBar: const KarniAppBar(title: 'Archived'),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          for (final section in sections)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SectionCard(
                padding: 0,
                child: ListTile(
                  minVerticalPadding: 14,
                  leading: Icon(section.icon, color: AppColors.primary),
                  title: Text(
                    section.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(section.description),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => section.page),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ArchivedSuppliersScreen extends StatefulWidget {
  const _ArchivedSuppliersScreen();

  @override
  State<_ArchivedSuppliersScreen> createState() =>
      _ArchivedSuppliersScreenState();
}

class _ArchivedSuppliersScreenState extends State<_ArchivedSuppliersScreen> {
  late final Stream<List<Supplier>> _suppliers;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _suppliers = context.read<InventoryService>().watchArchivedSuppliers();
  }

  Future<void> _restore(Supplier supplier) async {
    setState(() => _busy = true);
    try {
      await context.read<InventoryService>().restoreSupplier(supplier.id);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Supplier restored.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not restore supplier.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const KarniAppBar(title: 'Archived Suppliers'),
    body: StreamBuilder<List<Supplier>>(
      stream: _suppliers,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Could not load archived suppliers.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.data!.isEmpty) {
          return const Center(child: Text('There are no archived suppliers.'));
        }
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            for (final supplier in snapshot.data!)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SectionCard(
                  padding: 0,
                  child: ListTile(
                    leading: const Icon(Icons.store_outlined),
                    title: Text(supplier.name),
                    subtitle: supplier.contactInfo == null
                        ? null
                        : Text(supplier.contactInfo!),
                    trailing: IconButton(
                      tooltip: 'Restore supplier',
                      onPressed: _busy ? null : () => _restore(supplier),
                      icon: const Icon(Icons.unarchive_outlined),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
