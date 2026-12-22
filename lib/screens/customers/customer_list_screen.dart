import 'package:flutter/material.dart';
import 'package:karnisiento/models/customer.dart';
import 'package:karnisiento/screens/customers/archived_customers_screen.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/services/sales_service.dart';
import 'package:karnisiento/widgets/customer_picker.dart';
import 'package:karnisiento/widgets/customer_photo.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class CustomerListScreen extends StatefulWidget {
  const CustomerListScreen({
    super.key,
    this.initialFilter,
    this.filterVersion = 0,
  });
  final String? initialFilter;
  final int filterVersion;
  @override
  State<CustomerListScreen> createState() => _CustomerListScreenState();
}

class _CustomerListScreenState extends State<CustomerListScreen> {
  late final Stream<List<Customer>> _customers;
  String _search = '';
  @override
  void initState() {
    super.initState();
    _customers = context.read<SalesService>().watchCustomers();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    floatingActionButton: AddFab(
      tooltip: 'Add customer',
      heroTag: 'customers-add-fab',
      onPressed: () =>
          showDialog(context: context, builder: (_) => const CustomerForm()),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search customers',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (value) =>
                      setState(() => _search = value.toLowerCase().trim()),
                ),
              ),
              IconButton(
                tooltip: 'Archived customers',
                icon: const Icon(Icons.archive_outlined),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ArchivedCustomersScreen(),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<Customer>>(
            stream: _customers,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text('Could not load customers: ${snapshot.error}'),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final customers = snapshot.data!
                  .where((c) => c.name.toLowerCase().contains(_search))
                  .toList();
              if (customers.isEmpty) {
                return const Center(child: Text('No customers found.'));
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 96),
                children: [
                  for (final customer in customers)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SectionCard(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CustomerAvatar(photoUrl: customer.photoUrl),
                          title: Text(customer.name),
                          subtitle: Text(
                            customer.contact.trim().isEmpty
                                ? 'Mobile number required'
                                : customer.contact,
                          ),
                          trailing: Text(
                            formatPeso(customer.outstandingBalance),
                          ),
                          onTap: () => Navigator.pushNamed(
                            context,
                            AppRoutes.customerDetails,
                            arguments: customer,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}
