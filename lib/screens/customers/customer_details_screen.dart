import 'package:karnisiento/models/sales_log_entry.dart';
import 'package:karnisiento/screens/sales/receipt_screen.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/customer.dart';
import 'package:karnisiento/screens/sales/transaction_details_screen.dart';
import 'package:karnisiento/services/sales_service.dart';
import 'package:karnisiento/services/cloudinary_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:karnisiento/widgets/customer_photo.dart';
import 'package:karnisiento/widgets/customer_picker.dart';
import 'package:karnisiento/widgets/typed_confirmation_dialog.dart';
import 'package:provider/provider.dart';

class CustomerDetailsScreen extends StatefulWidget {
  const CustomerDetailsScreen({super.key, required this.customer});

  final Customer customer;

  @override
  State<CustomerDetailsScreen> createState() => _CustomerDetailsScreenState();
}

class _CustomerDetailsScreenState extends State<CustomerDetailsScreen> {
  late final Stream<Customer?> _customer;
  late final Stream<List<SalesLogEntry>> _transactions;
  bool _savingPhoto = false;
  bool _archiving = false;

  Future<void> _deleteCustomer(Customer customer) async {
    final confirmed = await TypedConfirmationDialog.show(
      context,
      title: 'Permanently delete customer?',
      message: 'This cannot be undone. Settle all outstanding transactions first. Sales history will remain. Type the customer name or ID to confirm.',
      confirmLabel: 'Delete permanently',
      acceptedValues: [customer.name, customer.id],
    );
    if (!confirmed || !mounted) return;
    setState(() => _archiving = true);
    try {
      await context.read<SalesService>().deleteArchivedCustomer(
        customer.id,
        requireArchived: false,
      );
      if (mounted) Navigator.pop(context);
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete customer.')),
        );
      }
    } finally {
      if (mounted) setState(() => _archiving = false);
    }
  }

  Future<void> _archiveCustomer(Customer customer) async {
    final confirmed = await TypedConfirmationDialog.show(
      context,
      title: 'Archive customer?',
      message: 'The customer can be restored later. Outstanding transactions must be settled first.',
      confirmLabel: 'Archive',
      acceptedValues: [customer.name, customer.id],
    );
    if (!confirmed || !mounted) return;
    setState(() => _archiving = true);
    try {
      await context.read<SalesService>().archiveCustomer(customer.id);
      if (mounted) Navigator.pop(context);
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not archive customer.')),
        );
      }
    } finally {
      if (mounted) setState(() => _archiving = false);
    }
  }

  Future<void> _showPhotoOptions(bool hasPhoto) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.add_a_photo_outlined),
              title: Text(hasPhoto ? 'Change photo' : 'Add photo'),
              onTap: () => Navigator.pop(context, 'change'),
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Remove photo'),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'remove') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Remove profile photo?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Remove'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      await _changePhoto(remove: true);
    } else {
      await _changePhoto();
    }
  }

  Future<void> _changePhoto({bool remove = false}) async {
    try {
      final photo = remove ? null : await pickCustomerPhoto(context);
      if (!mounted || (!remove && photo == null)) return;
      setState(() => _savingPhoto = true);
      final url = photo == null
          ? null
          : (await CloudinaryService().uploadCustomerPhoto(photo)).url;
      if (!mounted) return;
      await context.read<SalesService>().updateCustomerPhoto(
        widget.customer.id,
        url,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update the customer photo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingPhoto = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final service = context.read<SalesService>();
    _customer = service.watchCustomer(widget.customer.id);
    _transactions = service.watchSalesLog(customerId: widget.customer.id);
  }

  Future<void> _openTransaction(String id) async {
    try {
      final receipt = await context.read<SalesService>().getReceipt(id);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TransactionDetailsScreen(receipt: receipt),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open this transaction.')),
      );
    }
  }

  Future<void> _openPayment(String id) async {
    try {
      final receipt = await context.read<SalesService>().getDebtPaymentReceipt(
        id,
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ReceiptScreen(paymentReceipt: receipt),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open payment receipt.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const KarniAppBar(title: 'Customer Details'),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          StreamBuilder<Customer?>(
            stream: _customer,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Could not refresh customer information.');
              }
              if (snapshot.connectionState == ConnectionState.active &&
                  snapshot.data == null) {
                return const Text('Customer unavailable.');
              }
              final customer = snapshot.data ?? widget.customer;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        children: [
                          Semantics(
                            button: true,
                            label: 'Edit profile photo',
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _savingPhoto
                                  ? null
                                  : () => _showPhotoOptions(
                                      customer.photoUrl != null &&
                                          customer.photoUrl!.isNotEmpty,
                                    ),
                              child: Stack(
                                children: [
                                  CustomerAvatar(
                                    photoUrl: customer.photoUrl,
                                    radius: 44,
                                  ),
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: Container(
                                      padding: const EdgeInsets.all(5),
                                      decoration: const BoxDecoration(
                                        color: AppColors.primary,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.camera_alt,
                                        color: AppColors.onPrimary,
                                        size: 17,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            customer.name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SectionCard(
                    child: Row(
                      children: [
                        const Icon(
                          Icons.account_balance_wallet_outlined,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 12),
                        const Expanded(child: Text('Outstanding balance')),
                        Text(
                          formatPeso(customer.outstandingBalance),
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Personal information',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Edit customer information',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => showDialog<Customer>(
                                context: context,
                                builder: (_) =>
                                    CustomerForm(customer: customer),
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 24),
                        _InfoRow(
                          Icons.phone_outlined,
                          'Mobile number',
                          customer.contact,
                        ),
                        _InfoRow(
                          Icons.location_on_outlined,
                          'Address',
                          customer.address,
                        ),
                        _InfoRow(Icons.notes_outlined, 'Notes', customer.notes),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          const Text(
            'Transactions',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          StreamBuilder<List<SalesLogEntry>>(
            stream: _transactions,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Could not load transactions.');
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs = snapshot.data!;
              if (docs.isEmpty) {
                return const SectionCard(child: Text('No transactions yet.'));
              }
              return Column(
                children: [
                  for (final doc in docs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SectionCard(
                        child: Builder(
                          builder: (context) {
                            final data = doc.data;
                            final date = doc.date;
                            final total =
                                (data[doc.isDebtPayment
                                            ? 'amountCentavos'
                                            : 'totalCentavos']
                                        as num?)
                                    ?.toInt() ??
                                0;
                            final balance =
                                (data['balanceCentavos'] as num?)?.toInt() ?? 0;
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                formatPeso(total),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              subtitle: Text(
                                '${date == null ? 'Date unavailable' : DateFormat('MMM d, yyyy').format(date)} · '
                                '${doc.isDebtPayment
                                    ? 'Debt payment'
                                    : balance > 0
                                    ? 'Sale · Outstanding ${formatPeso(balance)}'
                                    : 'Sale · Paid'}',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => doc.isDebtPayment
                                  ? _openPayment(doc.id)
                                  : _openTransaction(doc.id),
                            );
                          },
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          DangerZone(
            description: 'Archive this customer for later restoration or permanently delete their profile. Outstanding transactions must be settled first.',
            children: [
              OutlinedButton.icon(
                onPressed: _archiving
                    ? null
                    : () => _archiveCustomer(widget.customer),
                icon: const Icon(Icons.archive_outlined),
                label: const Text('Archive Customer'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.debtFg,
                  side: const BorderSide(color: AppColors.debtFg),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _archiving
                    ? null
                    : () => _deleteCustomer(widget.customer),
                icon: const Icon(Icons.delete_forever_outlined),
                label: const Text('Delete Customer Permanently'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.debtFg,
                  side: const BorderSide(color: AppColors.debtFg),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 21, color: AppColors.textMuted),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 2),
              Text(value.trim().isEmpty ? 'Not provided' : value),
            ],
          ),
        ),
      ],
    ),
  );
}
