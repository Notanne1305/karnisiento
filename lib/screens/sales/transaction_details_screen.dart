import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/transaction.dart';
import 'package:karnisiento/screens/sales/outstanding_payment_screen.dart';
import 'package:karnisiento/services/sales_service.dart';
import 'package:provider/provider.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';

class TransactionDetailsScreen extends StatefulWidget {
  const TransactionDetailsScreen({super.key, required this.receipt});
  final SaleReceipt receipt;

  @override
  State<TransactionDetailsScreen> createState() =>
      _TransactionDetailsScreenState();
}

class _TransactionDetailsScreenState extends State<TransactionDetailsScreen> {
  late SaleReceipt receipt = widget.receipt;

  Future<void> _payBalance() async {
    final saved = await OutstandingPaymentScreen.open(
      context,
      receipt.transactionId,
      receipt.balanceCentavos,
    );
    if (!saved || !mounted) return;
    try {
      final updated = await context.read<SalesService>().getReceipt(
        receipt.transactionId,
      );
      if (mounted) setState(() => receipt = updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment saved. Reopen the transaction to refresh.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const KarniAppBar(title: 'Transaction Details'),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Transaction information',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 10),
                _DetailRow('Transaction ID', receipt.transactionId),
                if (receipt.date != null)
                  _DetailRow(
                    'Date',
                    DateFormat('MMM d, yyyy').format(receipt.date!),
                  ),
                _DetailRow('Customer', receipt.customerName ?? 'Walk-in'),
                _DetailRow(
                  'Payment method',
                  receipt.paymentMethod ?? 'Not recorded',
                ),
                if (receipt.paymentReference != null)
                  _DetailRow('Reference', receipt.paymentReference!),
                if (receipt.paymentPhotoUrl != null)
                  TextButton.icon(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => Dialog(
                        child: InteractiveViewer(
                          child: Image.network(
                            receipt.paymentPhotoUrl!,
                            errorBuilder: (_, _, _) => const Padding(
                              padding: EdgeInsets.all(24),
                              child: Text('Could not load payment photo.'),
                            ),
                          ),
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.photo_outlined),
                    label: const Text('View payment photo'),
                  ),
                _DetailRow(
                  'Status',
                  receipt.balanceCentavos == 0 ? 'Paid' : 'Outstanding',
                ),
                if (receipt.paymentDueDate != null)
                  _DetailRow(
                    'Due date',
                    DateFormat('MMM d, yyyy').format(receipt.paymentDueDate!),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Products',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                for (final item in receipt.items) ...[
                  const Divider(height: 18),
                  _DetailRow(
                    item.productName,
                    formatPeso(item.lineTotalCentavos),
                  ),
                  Text(
                    '${item.quantity} ${item.sellUnit} · ${formatPeso(item.pricePerKgCentavos)}/kg',
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          SectionCard(
            child: Column(
              children: [
                _DetailRow('Total', formatPeso(receipt.totalCentavos)),
                _DetailRow(
                  'Amount paid',
                  formatPeso(receipt.amountPaidCentavos),
                ),
                _DetailRow('Balance', formatPeso(receipt.balanceCentavos)),
                if (receipt.cashReceivedCentavos != null) ...[
                  _DetailRow(
                    'Cash received',
                    formatPeso(receipt.cashReceivedCentavos!),
                  ),
                  _DetailRow(
                    'Change',
                    formatPeso(
                      receipt.cashReceivedCentavos! > receipt.totalCentavos
                          ? receipt.cashReceivedCentavos! -
                                receipt.totalCentavos
                          : 0,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (receipt.balanceCentavos > 0) ...[
            ElevatedButton.icon(
              onPressed: _payBalance,
              icon: const Icon(Icons.payments_outlined),
              label: const Text('Pay Outstanding Balance'),
            ),
            const SizedBox(height: 8),
          ],
          ElevatedButton.icon(
            onPressed: () => Navigator.pushNamed(
              context,
              AppRoutes.receipt,
              arguments: receipt,
            ),
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('View Receipt'),
          ),
        ],
      ),
    ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}
