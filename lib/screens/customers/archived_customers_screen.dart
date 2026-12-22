import 'package:flutter/material.dart';
import 'package:karnisiento/models/customer.dart';
import 'package:karnisiento/services/sales_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/customer_photo.dart';
import 'package:karnisiento/widgets/typed_confirmation_dialog.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class ArchivedCustomersScreen extends StatefulWidget {
  const ArchivedCustomersScreen({super.key});

  @override
  State<ArchivedCustomersScreen> createState() =>
      _ArchivedCustomersScreenState();
}

class _ArchivedCustomersScreenState extends State<ArchivedCustomersScreen> {
  late final SalesService _service;
  late final Stream<List<Customer>> _customers;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _service = context.read<SalesService>();
    _customers = _service.watchArchivedCustomers();
  }

  Future<void> _action(Customer customer, {required bool delete}) async {
    if (delete) {
      final confirmed = await TypedConfirmationDialog.show(
        context,
        title: 'Permanently delete customer?',
        message: 'This cannot be undone. Existing sales history will remain. Type the customer name or ID to confirm.',
        confirmLabel: 'Delete permanently',
        acceptedValues: [customer.name, customer.id],
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      if (delete) {
        await _service.deleteArchivedCustomer(customer.id);
      } else {
        await _service.restoreCustomer(customer.id);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              delete ? 'Customer permanently deleted.' : 'Customer restored.',
            ),
          ),
        );
      }
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update archived customer.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const KarniAppBar(title: 'Archived Customers'),
    body: StreamBuilder<List<Customer>>(
      stream: _customers,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Could not load archived customers.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final customers = snapshot.data!;
        if (customers.isEmpty) {
          return const Center(child: Text('There are no archived customers.'));
        }
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            for (final customer in customers)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SectionCard(
                  padding: 0,
                  child: ListTile(
                    leading: CustomerAvatar(photoUrl: customer.photoUrl),
                    title: Text(customer.name),
                    subtitle: Text(
                      customer.contact.isEmpty
                          ? 'No mobile number'
                          : customer.contact,
                    ),
                    trailing: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : PopupMenuButton<String>(
                            tooltip: 'Customer archive actions',
                            onSelected: (action) =>
                                _action(customer, delete: action == 'delete'),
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
              ),
          ],
        );
      },
    ),
  );
}
