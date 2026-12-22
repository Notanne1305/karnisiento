import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:karnisiento/models/inventory_log.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class PriceHistoryReceiptEntry {
  const PriceHistoryReceiptEntry({
    required this.pricePerKgCentavos,
    required this.reason,
    this.changedAt,
    this.note,
    this.previousPriceCentavos,
  });

  final int pricePerKgCentavos;
  final String reason;
  final DateTime? changedAt;
  final String? note;
  final int? previousPriceCentavos;
}

class HistoryReceiptPdfBuilder {
  HistoryReceiptPdfBuilder._();

  static final NumberFormat _amountFormat = NumberFormat('#,##0.00', 'en_US');
  static final DateFormat _dateFormat = DateFormat('MMM d, yyyy h:mm a');

  static String formatReceiptPeso(int centavos) =>
      'PHP ${_amountFormat.format(centavos / 100)}';

  static String formatQuantity(double value) =>
      value.toStringAsFixed(value % 1 == 0 ? 0 : 2);

  static Future<Uint8List> buildPriceAdjustmentReceipt({
    required String productName,
    required String batchLabel,
    required String source,
    required String unit,
    required int currentPriceCentavos,
    required List<PriceHistoryReceiptEntry> entries,
    PdfPageFormat format = PdfPageFormat.roll80,
    DateTime? printedAt,
  }) {
    final rows = entries.indexed.map((indexedEntry) {
      final index = indexedEntry.$1 + 1;
      final entry = indexedEntry.$2;
      final dateText = entry.changedAt == null
          ? 'Date not recorded'
          : _dateFormat.format(entry.changedAt!);
      final subtitle = entry.note == null
          ? dateText
          : '$dateText - ${entry.note}';
      final previous = entry.previousPriceCentavos;
      final delta = previous == null
          ? null
          : entry.pricePerKgCentavos - previous;
      final deltaText = delta == null || delta == 0
          ? null
          : '(${delta > 0 ? '+' : '-'}${formatReceiptPeso(delta.abs())})';

      return _ReceiptItemRow(
        sequence: index,
        title: entry.reason,
        subtitle: subtitle,
        value: '${formatReceiptPeso(entry.pricePerKgCentavos)}/$unit',
        subValue: deltaText,
      );
    }).toList();

    return _buildLogDocument(
      format: format,
      reportTitle: 'PRICE ADJUSTMENT LOG',
      leftColumnHeader: 'ENTRY / DATE',
      rightColumnHeader: 'PRICE',
      metadata: [
        ('Item', productName),
        ('Batch', batchLabel),
        ('Source', source),
        ('Current Price', '${formatReceiptPeso(currentPriceCentavos)}/$unit'),
        ('Printed', _dateFormat.format(printedAt ?? DateTime.now())),
      ],
      rows: rows,
      summary: [
        ('Total Entries', '${entries.length}'),
        ('Current Price', '${formatReceiptPeso(currentPriceCentavos)}/$unit'),
      ],
    );
  }

  static Future<Uint8List> buildStockMovementReceipt({
    required String productName,
    required String batchLabel,
    required String source,
    required String unit,
    required double remainingQuantity,
    required List<InventoryLog> logs,
    PdfPageFormat format = PdfPageFormat.roll80,
    DateTime? printedAt,
  }) {
    final rows = logs.indexed.map((indexedLog) {
      final index = indexedLog.$1 + 1;
      final log = indexedLog.$2;
      final isOut = log.type == InventoryLogType.outStock;
      final quantity = log.type == InventoryLogType.adjustment
          ? log.quantity
          : (isOut ? -log.quantity : log.quantity);
      final prefix = quantity > 0 ? '+' : '';
      return _ReceiptItemRow(
        sequence: index,
        title: log.reason,
        subtitle:
            '${_dateFormat.format(log.timestamp)} - ${log.type.wireValue}',
        value: '$prefix${formatQuantity(quantity)} $unit',
      );
    }).toList();

    return _buildLogDocument(
      format: format,
      reportTitle: 'STOCK MOVEMENT LOG',
      leftColumnHeader: 'ENTRY / DATE',
      rightColumnHeader: 'QTY',
      metadata: [
        ('Item', productName),
        ('Batch', batchLabel),
        ('Source', source),
        ('Remaining', '${formatQuantity(remainingQuantity)} $unit'),
        ('Printed', _dateFormat.format(printedAt ?? DateTime.now())),
      ],
      rows: rows,
      summary: [
        ('Total Movements', '${logs.length}'),
        ('Remaining Stock', '${formatQuantity(remainingQuantity)} $unit'),
      ],
    );
  }

  static Future<Uint8List> _buildLogDocument({
    required PdfPageFormat format,
    required String reportTitle,
    required String leftColumnHeader,
    required String rightColumnHeader,
    required List<(String, String)> metadata,
    required List<_ReceiptItemRow> rows,
    required List<(String, String)> summary,
  }) {
    final theme = pw.ThemeData.withFont(
      base: pw.Font.courier(),
      bold: pw.Font.courierBold(),
    );
    final doc = pw.Document(theme: theme);
    final logWidgets = <pw.Widget>[
      pw.Center(
        child: pw.Text(
          'KARNISIENTO',
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
        ),
      ),
      pw.Center(
        child: pw.Text(
          'INVENTORY HISTORY LOG',
          style: const pw.TextStyle(fontSize: 8.5),
        ),
      ),
      pw.SizedBox(height: 4),
      _dashedDivider(),
      pw.Center(
        child: pw.Text(
          reportTitle,
          style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold),
        ),
      ),
      _dashedDivider(),
      for (final (label, value) in metadata) _keyValueRow(label, value),
      _dashedDivider(),
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            leftColumnHeader,
            style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(
            rightColumnHeader,
            style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
      _dashedDivider(),
      if (rows.isEmpty)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 6),
          child: pw.Center(
            child: pw.Text(
              'No records found.',
              style: const pw.TextStyle(fontSize: 8.5),
            ),
          ),
        )
      else
        for (final row in rows)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 5),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        '#${row.sequence.toString().padLeft(2, '0')}  ${row.title}',
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Text(
                        row.subtitle,
                        style: const pw.TextStyle(fontSize: 7.5),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 6),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      row.value,
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    if (row.subValue != null)
                      pw.Text(
                        row.subValue!,
                        style: const pw.TextStyle(fontSize: 7.5),
                      ),
                  ],
                ),
              ],
            ),
          ),
      _dashedDivider(),
      for (final (label, value) in summary)
        _keyValueRow(label, value, bold: true),
      _dashedDivider(),
      pw.SizedBox(height: 4),
      pw.Center(
        child: pw.Text(
          '--- END OF LOG ---',
          style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
        ),
      ),
    ];

    if (!format.height.isFinite) {
      doc.addPage(
        pw.Page(
          pageFormat: format,
          build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: logWidgets,
          ),
        ),
      );
    } else {
      doc.addPage(
        pw.MultiPage(
          pageFormat: format,
          build: (_) => [
            pw.Center(
              child: pw.SizedBox(
                width: 210,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: logWidgets,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return doc.save();
  }

  static pw.Widget _dashedDivider() => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 4),
    child: pw.Text(
      '----------------------------------------',
      maxLines: 1,
      style: const pw.TextStyle(fontSize: 8),
    ),
  );

  static pw.Widget _keyValueRow(
    String label,
    String value, {
    bool bold = false,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 2),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '$label:',
          style: pw.TextStyle(
            fontSize: 8.5,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: pw.Text(
            value,
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ),
      ],
    ),
  );
}

class _ReceiptItemRow {
  const _ReceiptItemRow({
    required this.sequence,
    required this.title,
    required this.subtitle,
    required this.value,
    this.subValue,
  });

  final int sequence;
  final String title;
  final String subtitle;
  final String value;
  final String? subValue;
}
