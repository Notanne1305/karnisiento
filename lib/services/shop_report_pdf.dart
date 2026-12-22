import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/services/report_service.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

enum ShopReportKind {
  sales('Sales report'),
  inventory('Inventory report'),
  balances('Outstanding balances report');

  const ShopReportKind(this.title);
  final String title;
}

class ShopReportPdf {
  static String money(int centavos) =>
      'PHP ${NumberFormat('#,##0.00', 'en_US').format(centavos / 100)}';

  static String periodLabel(ReportRange range) {
    final format = DateFormat('MMM d, yyyy');
    final last = DateTime(range.end.year, range.end.month, range.end.day - 1);
    return '${format.format(range.start)} - ${format.format(last)}';
  }

  static Future<Uint8List> build(
    ShopReport report, {
    ShopReportKind kind = ShopReportKind.sales,
    PdfPageFormat format = PdfPageFormat.a4,
  }) async {
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Inter-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Inter-Bold.ttf'),
    );
    final doc = pw.Document(
      title: 'KarniSiento ${kind.title}',
      version: PdfVersion.pdf_1_4,
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );
    final date = DateFormat('MMM d, yyyy h:mm a');
    pw.Widget heading(String title) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 18, bottom: 8),
      child: pw.Text(
        title,
        style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
      ),
    );
    pw.Widget table(List<String> headers, List<List<String>> rows) =>
        rows.isEmpty
        ? pw.Text('No records found.')
        : pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
            ),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellAlignment: pw.Alignment.centerLeft,
            cellPadding: const pw.EdgeInsets.all(5),
          );
    doc.addPage(
      pw.MultiPage(
        pageFormat: format,
        margin: const pw.EdgeInsets.all(32),
        maxPages: 1000,
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 9),
          ),
        ),
        build: (_) => [
          pw.Text(
            'KARNISIENTO',
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(kind.title, style: const pw.TextStyle(fontSize: 14)),
          pw.SizedBox(height: 8),
          if (kind == ShopReportKind.sales)
            pw.Text('Period: ${periodLabel(report.range)}'),
          pw.Text('Generated: ${date.format(report.generatedAt)}'),
          if (report.fromCache)
            pw.Text('Some data was loaded from the local cache.'),
          if (kind == ShopReportKind.sales) ...[
            heading('Sales summary'),
            table(
              ['Metric', 'Amount'],
              [
                ['Sales revenue', money(report.revenue)],
                ['Collections in period', money(report.collections)],
                ['Transactions', '${report.sales.length}'],
                [
                  'Average sale',
                  money(
                    report.sales.isEmpty
                        ? 0
                        : (report.revenue / report.sales.length).round(),
                  ),
                ],
              ],
            ),
            heading('Sales in period'),
            table(
              ['Date', 'Customer', 'Total', 'Current balance'],
              [
                for (final sale in report.sales)
                  [
                    date.format(sale.date),
                    sale.customer,
                    money(sale.total),
                    money(sale.balance),
                  ],
              ],
            ),
          ],
          if (kind == ShopReportKind.inventory) ...[
            heading('Current inventory'),
            table(
              ['Product', 'Available quantity'],
              [
                for (final item in report.stock)
                  [
                    item.name,
                    '${item.quantity.toStringAsFixed(2)} ${item.unit}',
                  ],
              ],
            ),
          ],
          if (kind == ShopReportKind.balances) ...[
            heading('Current outstanding balances'),
            pw.Text('Total outstanding: ${money(report.outstanding)}'),
            table(
              ['Customer', 'Balance'],
              [
                for (final debt in report.debts)
                  [debt.name, money(debt.balance)],
              ],
            ),
          ],
        ],
      ),
    );
    return doc.save();
  }
}
