import 'package:karnisiento/models/sales_log_entry.dart';
import 'package:karnisiento/screens/sales/receipt_screen.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/services/sales_service.dart';
import 'package:karnisiento/screens/sales/transaction_details_screen.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/customer_photo.dart';
import 'package:karnisiento/widgets/customer_picker.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:karnisiento/screens/sales/outstanding_payment_screen.dart';
import 'package:provider/provider.dart';

class TransactionHistoryScreen extends StatefulWidget {
  const TransactionHistoryScreen({super.key});
  @override
  State<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState extends State<TransactionHistoryScreen> {
  late final Stream<List<SalesLogEntry>> _sales;
  String _filter = 'All';
  String _search = '';
  @override
  void initState() {
    super.initState();
    _sales = context.read<SalesService>().watchSalesLog();
  }

  Future<void> _assign(String id) async {
    final result = await CustomerPicker.show(context, allowWalkIn: false);
    if (!mounted || result?.customer == null) return;
    try {
      await context.read<SalesService>().assignCustomer(
        id,
        result!.customer!.id,
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Customer assigned.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not assign customer: $error')),
        );
      }
    }
  }

  Future<void> _openTransaction(String id) async {
    try {
      final receipt = await context.read<SalesService>().getReceipt(id);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TransactionDetailsScreen(receipt: receipt),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open transaction: $error')),
        );
      }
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
    floatingActionButton: AddFab(
      tooltip: 'New transaction',
      heroTag: 'transactions-add-fab',
      onPressed: () => Navigator.pushNamed(context, '/pos'),
    ),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Search transactions',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) =>
                setState(() => _search = value.trim().toLowerCase()),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              for (final filter in ['All', 'Paid', 'Partial', 'Debt payment'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter),
                    selected: _filter == filter,
                    selectedColor: AppColors.primary,
                    checkmarkColor: AppColors.onPrimary,
                    labelStyle: TextStyle(
                      color: _filter == filter
                          ? AppColors.onPrimary
                          : AppColors.text,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<SalesLogEntry>>(
            stream: _sales,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text('Could not load sales: ${snapshot.error}'),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs = snapshot.data!.where((doc) {
                final data = doc.data;
                final name = data['customerName'] as String? ?? 'Walk-in';
                final status = doc.isDebtPayment
                    ? 'Debt payment'
                    : data['status'] == 'paid'
                    ? 'Paid'
                    : 'Partial';
                return (name.toLowerCase().contains(_search) ||
                        status.toLowerCase().contains(_search)) &&
                    (_filter == 'All' || _filter == status);
              }).toList();
              if (docs.isEmpty) {
                return const Center(child: Text('No transactions found.'));
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 96),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final doc = docs[index];
                  final data = doc.data;
                  final name = data['customerName'] as String? ?? 'Walk-in';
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
                  final walkIn = (data['customerId'] as String? ?? '').isEmpty;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SectionCard(
                      onTap: () => doc.isDebtPayment
                          ? _openPayment(doc.id)
                          : _openTransaction(doc.id),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CustomerAvatar(
                            photoUrl: doc.customerPhotoUrl,
                            radius: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${doc.isDebtPayment ? 'Debt payment' : 'Sale'} · ${date == null ? 'Date unavailable' : DateFormat('MMM d, yyyy').format(date)}',
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                  ),
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      formatPeso(total),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                                if (doc.isDebtPayment)
                                  Text(
                                    'Payment received · ${data['method'] ?? 'Not recorded'}',
                                  )
                                else
                                  Text('Balance ${formatPeso(balance)}'),
                                if (!doc.isDebtPayment && balance > 0)
                                  TextButton.icon(
                                    onPressed: () async {
                                      final saved =
                                          await OutstandingPaymentScreen.open(
                                            context,
                                            doc.id,
                                            balance,
                                          );
                                      if (saved && context.mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text('Payment recorded.'),
                                          ),
                                        );
                                      }
                                    },
                                    icon: const Icon(Icons.payments_outlined),
                                    label: const Text('Pay balance'),
                                  ),
                                if (!doc.isDebtPayment && walkIn)
                                  TextButton.icon(
                                    onPressed: () => _assign(doc.id),
                                    icon: const Icon(Icons.person_add_alt),
                                    label: const Text('Assign customer'),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}
