import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/services/firestore_paths.dart';

enum ReportPeriod { today, week, month }

class ReportRange {
  ReportRange(this.start, this.end);

  final DateTime start;
  final DateTime end;

  factory ReportRange.forPeriod(ReportPeriod period, DateTime now) {
    final day = DateTime(now.year, now.month, now.day);
    final start = switch (period) {
      ReportPeriod.today => day,
      ReportPeriod.week => DateTime(day.year, day.month, day.day - 6),
      ReportPeriod.month => DateTime(day.year, day.month, 1),
    };
    return ReportRange(start, DateTime(day.year, day.month, day.day + 1));
  }
}

class ReportSale {
  const ReportSale(this.date, this.customer, this.total, this.balance);
  final DateTime date;
  final String customer;
  final int total;
  final int balance;
}

class ReportStock {
  const ReportStock(this.name, this.quantity, this.unit);
  final String name;
  final double quantity;
  final String unit;
}

class ReportDebt {
  const ReportDebt(this.name, this.balance);
  final String name;
  final int balance;
}

class ShopReport {
  const ShopReport({
    required this.range,
    required this.generatedAt,
    required this.sales,
    required this.collections,
    required this.stock,
    required this.debts,
    required this.fromCache,
  });

  final ReportRange range;
  final DateTime generatedAt;
  final List<ReportSale> sales;
  final int collections;
  final List<ReportStock> stock;
  final List<ReportDebt> debts;
  final bool fromCache;

  int get revenue => sales.fold(0, (total, sale) => total + sale.total);
  int get outstanding => debts.fold(0, (total, debt) => total + debt.balance);
}

class ReportService {
  ReportService(this.paths);
  final FirestorePaths paths;

  Future<ShopReport> fetch(ReportRange range) async {
    final start = Timestamp.fromDate(range.start);
    final end = Timestamp.fromDate(range.end);
    final results = await Future.wait([
      paths
          .transactions()
          .where('date', isGreaterThanOrEqualTo: start)
          .where('date', isLessThan: end)
          .get(),
      paths
          .payments()
          .where('date', isGreaterThanOrEqualTo: start)
          .where('date', isLessThan: end)
          .get(),
      paths.products().get(),
      paths.batches().get(),
      paths.customers().where('outstandingBalance', isGreaterThan: 0).get(),
    ]);

    bool voided(Map<String, dynamic> data) =>
        data['isVoided'] == true ||
        const {
          'voided',
          'cancelled',
        }.contains((data['status'] as String?)?.toLowerCase());
    int amount(Object? value) => (value as num?)?.toInt() ?? 0;

    final sales = <ReportSale>[];
    var collections = 0;
    for (final doc in results[0].docs) {
      final data = doc.data();
      if (voided(data)) continue;
      final date = data['date'];
      if (date is! Timestamp) continue;
      final name = (data['customerName'] as String?)?.trim();
      sales.add(
        ReportSale(
          date.toDate(),
          name == null || name.isEmpty
              ? ((data['customerId'] as String?)?.isNotEmpty == true
                    ? 'Customer'
                    : 'Walk-in')
              : name,
          amount(data['totalCentavos']),
          amount(data['balanceCentavos']),
        ),
      );
      collections += amount(
        data['checkoutPaidCentavos'] ?? data['amountPaidCentavos'],
      );
    }
    for (final doc in results[1].docs) {
      final data = doc.data();
      if (!voided(data)) {
        collections += amount(data['amountCentavos'] ?? data['amount']);
      }
    }
    sales.sort((a, b) => b.date.compareTo(a.date));

    final batches = results[3].docs
        .map((doc) => InventoryBatch.fromMap({...doc.data(), 'id': doc.id}))
        .where((batch) => !batch.isArchived);
    final quantities = <(String, String), double>{};
    for (final batch in batches) {
      final key = (batch.productId, batch.unit);
      quantities[key] =
          (quantities[key] ?? 0) +
          (batch.remainingQuantity > 0 ? batch.remainingQuantity : 0);
    }
    final stock = <ReportStock>[];
    for (final doc in results[2].docs) {
      final product = Product.fromMap({...doc.data(), 'id': doc.id});
      if (product.isArchived) continue;
      final units = quantities.keys.where((key) => key.$1 == product.id);
      if (units.isEmpty) {
        stock.add(ReportStock(product.name, 0, product.sellUnit));
      } else {
        for (final key in units) {
          stock.add(ReportStock(product.name, quantities[key]!, key.$2));
        }
      }
    }
    stock.sort((a, b) => a.name.compareTo(b.name));
    final debts =
        results[4].docs
            .where((doc) => doc.data()['isArchived'] != true)
            .map(
              (doc) => ReportDebt(
                doc.data()['name'] as String? ?? 'Customer',
                amount(doc.data()['outstandingBalance']),
              ),
            )
            .toList()
          ..sort((a, b) => b.balance.compareTo(a.balance));
    return ShopReport(
      range: range,
      generatedAt: DateTime.now(),
      sales: sales,
      collections: collections,
      stock: stock,
      debts: debts,
      fromCache: results.any((result) => result.metadata.isFromCache),
    );
  }
}
