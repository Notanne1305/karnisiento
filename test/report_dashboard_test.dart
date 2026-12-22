import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/screens/reports/report_dashboard.dart';
import 'package:karnisiento/services/report_service.dart';
import 'package:karnisiento/utils/app_theme.dart';

ShopReport sampleReport({bool empty = false}) {
  final now = DateTime(2026, 12, 22, 10);
  return ShopReport(
    range: ReportRange.forPeriod(ReportPeriod.week, now),
    generatedAt: now,
    sales: empty
        ? []
        : [
            ReportSale(now, 'Ana', 25000, 5000),
            ReportSale(DateTime(2026, 12, 20), 'Walk-in', 12000, 0),
          ],
    collections: empty ? 0 : 32000,
    stock: empty ? [] : const [ReportStock('Pork Belly', 12.5, 'kg')],
    debts: empty ? [] : const [ReportDebt('Ana', 5000)],
    fromCache: false,
  );
}

void main() {
  test('sales buckets match the selected range and totals', () {
    final buckets = reportSalesBuckets(sampleReport(), ReportPeriod.week);
    expect(buckets, hasLength(7));
    expect(buckets.last.centavos, 25000);
    expect(
      buckets.fold<int>(0, (total, bucket) => total + bucket.centavos),
      37000,
    );
  });

  for (final width in [360.0, 1100.0]) {
    testWidgets('dashboard renders at width $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ReportDashboard(
              report: sampleReport(),
              period: ReportPeriod.week,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Report overview'), findsOneWidget);
      expect(find.text('Sales trend'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('View all inventory'), 350);
      await tester.tap(find.text('View all inventory'));
      await tester.pumpAndSettle();
      expect(find.text('Pork Belly'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty reports show useful chart states', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: ReportDashboard(
            report: sampleReport(empty: true),
            period: ReportPeriod.week,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No sales in this period.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
