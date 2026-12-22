import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/transaction.dart';
import 'package:karnisiento/models/outstanding_payment_receipt.dart';
import 'package:karnisiento/services/firestore_paths.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

class ReceiptScreen extends StatelessWidget {
  const ReceiptScreen({super.key, this.receipt, this.paymentReceipt});
  final SaleReceipt? receipt;
  final OutstandingPaymentReceipt? paymentReceipt;
  String get receiptId => paymentReceipt?.id ?? receipt?.transactionId ?? '';
  static const receiptPaper = PdfPageFormat(
    4 * PdfPageFormat.inch,
    6 * PdfPageFormat.inch,
  );

  String _amount(int cents) =>
      'PHP ${NumberFormat('#,##0.00').format(cents / 100)}';

  Future<Uint8List> _pdf(
    PdfPageFormat format, {
    String shopName = 'KarniSiento',
    String? address,
    String? phone,
  }) async {
    final sale = receipt;
    final payment = paymentReceipt;
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: pw.Font.courier(),
        bold: pw.Font.courierBold(),
      ),
    );
    pw.Widget rule() => pw.Center(
      child: pw.Text(
        List.filled(28, '*').join(),
        style: const pw.TextStyle(fontSize: 9),
      ),
    );
    pw.Widget row(String label, String value, {bool bold = false}) => pw.Row(
      children: [
        pw.Expanded(
          child: pw.Text(
            label,
            style: pw.TextStyle(
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      ],
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: format,
        margin: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 18),
        build: (_) => [
          pw.Center(
            child: pw.Text(
              shopName.toUpperCase(),
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
          ),
          if (address != null && address.isNotEmpty)
            pw.Center(
              child: pw.Text(
                address,
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 9),
              ),
            ),
          if (phone != null && phone.isNotEmpty)
            pw.Center(
              child: pw.Text(
                'Tel. $phone',
                style: const pw.TextStyle(fontSize: 9),
              ),
            ),
          pw.SizedBox(height: 6),
          rule(),
          pw.Center(
            child: pw.Text(
              payment != null
                  ? 'PAYMENT RECEIPT'
                  : sale!.paymentMethod == 'Cash' && sale.balanceCentavos == 0
                  ? 'CASH RECEIPT'
                  : sale.balanceCentavos > 0
                  ? 'CREDIT RECEIPT'
                  : 'SALES RECEIPT',
            ),
          ),
          rule(),
          pw.Text(
            'Receipt: $receiptId',
            style: const pw.TextStyle(fontSize: 8),
          ),
          if (payment != null || sale?.date != null)
            pw.Text(
              DateFormat('MMM d, yyyy').format(payment?.date ?? sale!.date!),
              style: const pw.TextStyle(fontSize: 8),
            ),
          pw.Text(
            'Customer: ${payment?.customerName ?? sale?.customerName ?? 'Walk-in'}',
            style: const pw.TextStyle(fontSize: 8),
          ),
          pw.SizedBox(height: 6),
          if (payment != null) ...[
            row('Description', 'Amount', bold: true),
            row('Balance payment', _amount(payment.amountCentavos)),
            pw.Text(
              'Sale: ${payment.transactionId}',
              style: const pw.TextStyle(fontSize: 9),
            ),
          ],
          if (sale != null) ...[
            row('Description', 'Price', bold: true),
            for (final item in sale.items) ...[
              row(item.productName, _amount(item.lineTotalCentavos)),
              pw.Text(
                '${item.quantity} ${item.sellUnit} @ ${_amount(item.pricePerKgCentavos)}/kg',
                style: const pw.TextStyle(fontSize: 9),
              ),
              pw.SizedBox(height: 5),
            ],
            rule(),
            row('Total', _amount(sale.totalCentavos), bold: true),
            row(
              sale.paymentMethod == 'Cash' ? 'Cash' : 'Amount paid',
              _amount(sale.amountPaidCentavos),
            ),
            if (sale.balanceCentavos > 0)
              row('Balance', _amount(sale.balanceCentavos)),
            if (sale.paymentMethod != null)
              if (sale.paymentMethod != 'Cash')
                row('Payment', sale.paymentMethod!),
          ],
          if (payment != null) ...[
            rule(),
            row('Payment', _amount(payment.amountCentavos), bold: true),
            row('Method', payment.method),
            if (payment.cashReceivedCentavos != null) ...[
              row('Cash received', _amount(payment.cashReceivedCentavos!)),
              row('Change', _amount(payment.changeCentavos)),
            ],
            if (payment.reference != null)
              pw.Text('Reference: ${payment.reference}'),
            if (payment.remainingCentavos != null)
              row('Remaining balance', _amount(payment.remainingCentavos!)),
          ],
          rule(),
          pw.Center(
            child: pw.Text(
              'THANK YOU!',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Center(
            child: pw.BarcodeWidget(
              barcode: pw.Barcode.code128(),
              data: receiptId,
              width: 150,
              height: 30,
              drawText: false,
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }

  Future<void> _print(BuildContext context) async {
    try {
      String shopName = 'KarniSiento';
      String? address;
      String? phone;
      try {
        final profile = await context.read<FirestorePaths>().profile().get();
        final data = profile.data();
        final name = (data?['businessName'] as String?)?.trim();
        if (name != null && name.isNotEmpty) shopName = name;
        address =
            data?['businessAddress'] as String? ?? data?['address'] as String?;
        phone = data?['businessPhone'] as String? ?? data?['phone'] as String?;
      } catch (_) {
        // Printing still works when the profile cannot be loaded.
      }
      if (!context.mounted) return;
      await Printing.layoutPdf(
        name: 'Receipt-$receiptId',
        format: receiptPaper,
        onLayout: (format) =>
            _pdf(format, shopName: shopName, address: address, phone: phone),
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not print receipt: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sale = receipt;
    final payment = paymentReceipt;
    return Scaffold(
      appBar: const KarniAppBar(title: 'Receipt'),
      body: SafeArea(
        child: sale == null && payment == null
            ? const Center(child: Text('Receipt unavailable.'))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: ClipPath(
                        clipper: _PaperClipper(),
                        child: Container(
                          color: const Color(0xfffaf9f6),
                          padding: const EdgeInsets.fromLTRB(20, 26, 20, 28),
                          child: DefaultTextStyle(
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              color: Color(0xff252525),
                              fontSize: 13,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'KARNISIENTO',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 2,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  'Receipt $receiptId',
                                  textAlign: TextAlign.center,
                                ),
                                if (payment != null || sale?.date != null)
                                  Text(
                                    DateFormat('MMM d, yyyy')
                                        .format(payment?.date ?? sale!.date!),
                                    textAlign: TextAlign.center,
                                  ),
                                Text(
                                  payment?.customerName ??
                                      sale?.customerName ??
                                      'Walk-in',
                                  textAlign: TextAlign.center,
                                ),
                                const _ReceiptRule(),
                                Text(
                                  payment != null
                                      ? 'PAYMENT RECEIPT'
                                      : sale!.balanceCentavos == 0
                                      ? 'SALES RECEIPT'
                                      : 'CREDIT RECEIPT',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    letterSpacing: 1,
                                  ),
                                ),
                                const _ReceiptRule(),
                                if (payment != null) ...[
                                  const _PaperRow(
                                    'Description',
                                    'Amount',
                                    bold: true,
                                  ),
                                  _PaperRow(
                                    'Balance payment',
                                    _amount(payment.amountCentavos),
                                  ),
                                  Text('Sale: ${payment.transactionId}'),
                                  const _ReceiptRule(),
                                  _PaperRow(
                                    'Payment',
                                    _amount(payment.amountCentavos),
                                    bold: true,
                                  ),
                                  _PaperRow('Method', payment.method),
                                  if (payment.cashReceivedCentavos != null) ...[
                                    _PaperRow(
                                      'Cash received',
                                      _amount(payment.cashReceivedCentavos!),
                                    ),
                                    _PaperRow(
                                      'Change',
                                      _amount(payment.changeCentavos),
                                    ),
                                  ],
                                  if (payment.reference != null)
                                    Text('Reference: ${payment.reference}'),
                                  if (payment.remainingCentavos != null)
                                    _PaperRow(
                                      'Remaining balance',
                                      _amount(payment.remainingCentavos!),
                                    ),
                                ],
                                if (sale != null) ...[
                                  const _PaperRow(
                                    'Description',
                                    'Price',
                                    bold: true,
                                  ),
                                  const SizedBox(height: 8),
                                  for (final item in sale.items) ...[
                                    _PaperRow(
                                      item.productName,
                                      _amount(item.lineTotalCentavos),
                                    ),
                                    Text(
                                      '${item.quantity} ${item.sellUnit} @ ${_amount(item.pricePerKgCentavos)}/kg',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xff666666),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                  ],
                                  const _ReceiptRule(),
                                  _PaperRow(
                                    'Total',
                                    _amount(sale.totalCentavos),
                                    bold: true,
                                  ),
                                  _PaperRow(
                                    'Amount paid',
                                    _amount(sale.amountPaidCentavos),
                                  ),
                                  _PaperRow(
                                    'Balance',
                                    _amount(sale.balanceCentavos),
                                  ),
                                  if (sale.paymentMethod != null)
                                    _PaperRow('Payment', sale.paymentMethod!),
                                ],
                                const _ReceiptRule(),
                                const Text(
                                  'THANK YOU!',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                CustomPaint(
                                  size: const Size(double.infinity, 36),
                                  painter: _ReceiptBars(receiptId),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () => _print(context),
                    icon: const Icon(Icons.print_outlined),
                    label: const Text('Print Receipt'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done'),
                  ),
                ],
              ),
      ),
    );
  }
}

class _PaperRow extends StatelessWidget {
  const _PaperRow(this.label, this.value, {this.bold = false});
  final String label;
  final String value;
  final bool bold;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ],
    ),
  );
}

class _ReceiptRule extends StatelessWidget {
  const _ReceiptRule();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: LayoutBuilder(
      builder: (context, constraints) => Text(
        List.filled((constraints.maxWidth / 8).floor(), '*').join(),
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: const TextStyle(fontSize: 12, color: Color(0xff555555)),
      ),
    ),
  );
}

class _PaperClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path()..moveTo(0, 4);
    const tooth = 12.0;
    for (double x = 0; x < size.width; x += tooth) {
      final end = (x + tooth).clamp(0.0, size.width);
      path.quadraticBezierTo((x + end) / 2, 12, end, 4);
    }
    path.lineTo(size.width, size.height - 4);
    for (double x = size.width; x > 0; x -= tooth) {
      final end = (x - tooth).clamp(0.0, size.width);
      path.quadraticBezierTo(
        (x + end) / 2,
        size.height - 12,
        end,
        size.height - 4,
      );
    }
    return path..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _ReceiptBars extends CustomPainter {
  const _ReceiptBars(this.id);
  final String id;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xff333333);
    final units = id.codeUnits.isEmpty ? [1] : id.codeUnits;
    final width = size.width / (units.length * 4);
    for (var i = 0; i < units.length; i++) {
      for (var bit = 0; bit < 4; bit++) {
        if ((units[i] >> bit) & 1 == 1) {
          canvas.drawRect(
            Rect.fromLTWH((i * 4 + bit) * width, 0, width, size.height),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ReceiptBars oldDelegate) =>
      id != oldDelegate.id;
}
