import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/services/report_service.dart';
import 'package:karnisiento/services/shop_report_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('report periods use local calendar boundaries', () {
    final now = DateTime(2026, 12, 3, 14);
    final week = ReportRange.forPeriod(ReportPeriod.week, now);
    expect(week.start, DateTime(2026, 11, 27));
    expect(week.end, DateTime(2026, 12, 4));
    expect(
      ReportRange.forPeriod(ReportPeriod.month, now).start,
      DateTime(2026, 12, 1),
    );
    expect(
      ReportRange.forPeriod(ReportPeriod.today, now).start,
      DateTime(2026, 12, 3),
    );
  });

  test('creates a multipage PDF with report totals', () async {
    final now = DateTime(2026, 12, 3);
    final report = ShopReport(
      range: ReportRange.forPeriod(ReportPeriod.today, now),
      generatedAt: now,
      sales: List.generate(
        150,
        (i) => ReportSale(now, 'Customer $i', 25000, 5000),
      ),
      collections: 3000000,
      stock: const [ReportStock('Pork Belly', 12.5, 'kg')],
      debts: const [ReportDebt('Customer', 5000)],
      fromCache: false,
    );
    expect(report.revenue, 3750000);
    expect(report.outstanding, 5000);
    expect(ShopReportPdf.money(report.revenue), 'PHP 37,500.00');
    final bytes = await ShopReportPdf.build(report);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    final content = String.fromCharCodes(bytes);
    expect(
      RegExp(r'/Type\s*/Page\b').allMatches(content).length,
      greaterThan(1),
    );
    for (final kind in [ShopReportKind.inventory, ShopReportKind.balances]) {
      final separate = await ShopReportPdf.build(report, kind: kind);
      final pages = RegExp(r'/Type\s*/Page\b')
          .allMatches(String.fromCharCodes(separate));
      expect(pages.length, 1, reason: '${kind.title} excludes the sales table');
    }
  });
}
