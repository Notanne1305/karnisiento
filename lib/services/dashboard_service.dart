import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:karnisiento/models/dashboard_data.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/services/firestore_paths.dart';

/// Aggregates Home dashboard metrics using bounded Firestore queries.
class DashboardService {
  DashboardService({required this.paths, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final FirestorePaths paths;
  final DateTime Function() _now;

  Stream<void> watchTransactionChanges() => paths
      .transactions()
      .orderBy('date', descending: true)
      .limit(50)
      .snapshots()
      .map<void>((_) {});

  Stream<void> watchPaymentChanges() => paths
      .payments()
      .orderBy('date', descending: true)
      .limit(50)
      .snapshots()
      .map<void>((_) {});

  /// Fetches and aggregates all dashboard blocks using date-range and filtered queries.
  Future<DashboardData> fetchDashboard() async {
    final now = _now();
    final todayStart = DateUtils.dateOnly(now);
    final tomorrowStart = todayStart.add(const Duration(days: 1));
    final sevenDaysStart = todayStart.subtract(const Duration(days: 6));

    final tx7DaysFuture = paths
        .transactions()
        .where(
          'date',
          isGreaterThanOrEqualTo: Timestamp.fromDate(sevenDaysStart),
        )
        .where('date', isLessThan: Timestamp.fromDate(tomorrowStart))
        .get();

    final paymentsTodayFuture = paths
        .payments()
        .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(todayStart))
        .where('date', isLessThan: Timestamp.fromDate(tomorrowStart))
        .get();

    final debtorsFuture = paths
        .customers()
        .where('outstandingBalance', isGreaterThan: 0)
        .get();

    final productsFuture = paths.products().get();

    final batchesFuture = paths
        .batches()
        .where('isArchived', isEqualTo: false)
        .get();

    final recentTxFuture = paths
        .transactions()
        .orderBy('date', descending: true)
        .limit(5)
        .get();

    final results = await Future.wait([
      tx7DaysFuture,
      paymentsTodayFuture,
      debtorsFuture,
      productsFuture,
      batchesFuture,
      recentTxFuture,
    ]);

    final tx7DaysSnap = results[0];
    final paymentsTodaySnap = results[1];
    final debtorsSnap = results[2];
    final productsSnap = results[3];
    final batchesSnap = results[4];
    final recentTxSnap = results[5];

    final isFromCache =
        tx7DaysSnap.metadata.isFromCache ||
        paymentsTodaySnap.metadata.isFromCache ||
        debtorsSnap.metadata.isFromCache ||
        productsSnap.metadata.isFromCache ||
        batchesSnap.metadata.isFromCache ||
        recentTxSnap.metadata.isFromCache;

    final debtorNamesById = <String, String>{};
    final resolvedCustomerPhotos = <String, String>{};
    final debtorDocs = <Map<String, dynamic>>[];
    for (final doc in debtorsSnap.docs) {
      final data = doc.data();
      final name = (data['name'] as String?)?.trim();
      if (name != null && name.isNotEmpty) {
        debtorNamesById[doc.id] = name;
      }
      final photoUrl = (data['photoUrl'] as String?)?.trim();
      if (photoUrl != null && photoUrl.isNotEmpty) {
        resolvedCustomerPhotos[doc.id] = photoUrl;
      }
      debtorDocs.add({'id': doc.id, ...data});
    }

    // Resolve names/photos for customers referenced by the recent transactions.
    final customerIdsToFetch = <String>{};
    for (final doc in recentTxSnap.docs) {
      final customerId = (doc.data()['customerId'] as String?)?.trim();
      if (customerId != null &&
          customerId.isNotEmpty &&
          !debtorNamesById.containsKey(customerId)) {
        customerIdsToFetch.add(customerId);
      }
    }

    final resolvedCustomerNames = Map<String, String>.from(debtorNamesById);
    if (customerIdsToFetch.isNotEmpty) {
      final customerDocs = await Future.wait(
        customerIdsToFetch.map((id) => paths.customers().doc(id).get()),
      );
      for (final doc in customerDocs) {
        final data = doc.data();
        final name = (data?['name'] as String?)?.trim();
        if (name != null && name.isNotEmpty) {
          resolvedCustomerNames[doc.id] = name;
        }
        final photoUrl = (data?['photoUrl'] as String?)?.trim();
        if (photoUrl != null && photoUrl.isNotEmpty) {
          resolvedCustomerPhotos[doc.id] = photoUrl;
        }
      }
    }

    return aggregate(
      now: now,
      sevenDayTransactions: tx7DaysSnap.docs
          .map((doc) => {'id': doc.id, ...doc.data()})
          .toList(),
      todayPayments: paymentsTodaySnap.docs
          .map((doc) => {'id': doc.id, ...doc.data()})
          .toList(),
      debtorCustomers: debtorDocs,
      products: productsSnap.docs
          .map((doc) => Product.fromMap({...doc.data(), 'id': doc.id}))
          .toList(),
      activeBatches: batchesSnap.docs
          .map((doc) => InventoryBatch.fromMap({...doc.data(), 'id': doc.id}))
          .toList(),
      recentTransactions: recentTxSnap.docs
          .map((doc) => {'id': doc.id, ...doc.data()})
          .toList(),
      customerNamesById: resolvedCustomerNames,
      customerPhotosById: resolvedCustomerPhotos,
      isFromCache: isFromCache,
    );
  }

  /// Pure aggregation helper exposed for deterministic unit testing.
  static DashboardData aggregate({
    required DateTime now,
    required List<Map<String, dynamic>> sevenDayTransactions,
    required List<Map<String, dynamic>> todayPayments,
    required List<Map<String, dynamic>> debtorCustomers,
    required List<Product> products,
    required List<InventoryBatch> activeBatches,
    required List<Map<String, dynamic>> recentTransactions,
    Map<String, String> customerNamesById = const {},
    Map<String, String> customerPhotosById = const {},
    bool isFromCache = false,
  }) {
    final todayStart = DateUtils.dateOnly(now);
    final sevenDaysStart = todayStart.subtract(const Duration(days: 6));

    final dailyTotals = List<int>.filled(7, 0);
    var todaySalesCentavos = 0;
    var yesterdaySalesCentavos = 0;
    var todayCheckoutPaidCentavos = 0;

    for (final tx in sevenDayTransactions) {
      if (_isVoided(tx)) continue;
      final date = _asDateTime(tx['date'] ?? tx['createdAt']);
      if (date == null) continue;
      final dayOnly = DateUtils.dateOnly(date);
      final dayIndex = dayOnly.difference(sevenDaysStart).inDays;
      if (dayIndex < 0 || dayIndex >= 7) continue;

      final total = (tx['totalCentavos'] as num?)?.toInt() ?? 0;
      dailyTotals[dayIndex] += total;

      if (dayIndex == 6) {
        todaySalesCentavos += total;
        todayCheckoutPaidCentavos +=
            (tx['checkoutPaidCentavos'] as num?)?.toInt() ??
            (tx['amountPaidCentavos'] as num?)?.toInt() ??
            0;
      } else if (dayIndex == 5) {
        yesterdaySalesCentavos += total;
      }
    }

    var todayDebtPaymentsCentavos = 0;
    for (final payment in todayPayments) {
      if (_isVoided(payment)) continue;
      final date = _asDateTime(payment['date'] ?? payment['createdAt']);
      if (date == null || DateUtils.dateOnly(date) != todayStart) continue;
      final amount =
          (payment['amountCentavos'] as num?)?.toInt() ??
          (payment['amount'] as num?)?.toInt() ??
          0;
      if (amount > 0) {
        todayDebtPaymentsCentavos += amount;
      }
    }

    var receivablesCentavos = 0;
    var dueTodayCount = 0;
    var dueTodayAmountCentavos = 0;
    var overdueCount = 0;
    var overdueAmountCentavos = 0;

    for (final customer in debtorCustomers) {
      if (customer['isArchived'] == true) continue;
      final balance = (customer['outstandingBalance'] as num?)?.toInt() ?? 0;
      if (balance <= 0) continue;

      receivablesCentavos += balance;
      final dueDate = _asDateTime(
        customer['paymentDueDate'] ??
            customer['dueDate'] ??
            customer['nextDueDate'],
      );
      if (dueDate == null) continue;
      final dueDay = DateUtils.dateOnly(dueDate);
      if (dueDay == todayStart) {
        dueTodayCount++;
        dueTodayAmountCentavos += balance;
      } else if (dueDay.isBefore(todayStart)) {
        overdueCount++;
        overdueAmountCentavos += balance;
      }
    }

    final activeProducts = products.where((p) => !p.isArchived).toList();
    final batchesByProduct = <String, List<InventoryBatch>>{};
    for (final batch in activeBatches) {
      if (batch.isArchived) continue;
      batchesByProduct.putIfAbsent(batch.productId, () => []).add(batch);
    }

    var lowStockCount = 0;
    final snapshotItems = <StockSnapshotItem>[];
    for (final product in activeProducts) {
      final productBatches = List<InventoryBatch>.from(
        batchesByProduct[product.id] ?? const [],
      );
      final kgLeft = productBatches.fold<double>(
        0.0,
        (total, batch) =>
            total +
            (batch.remainingQuantity > 0 ? batch.remainingQuantity : 0.0),
      );
      if (kgLeft > 0 && kgLeft <= product.lowStockKg) {
        lowStockCount++;
      }

      productBatches.sort((a, b) {
        final aHasStock = a.remainingQuantity > 0 ? 0 : 1;
        final bHasStock = b.remainingQuantity > 0 ? 0 : 1;
        if (aHasStock != bHasStock) return aHasStock.compareTo(bHasStock);
        final aTime = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bTime = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime);
      });

      final primaryBatch = productBatches.isNotEmpty
          ? productBatches.first
          : null;
      final primarySource = _resolveSource(productBatches);

      snapshotItems.add(
        StockSnapshotItem(
          product: product,
          kgLeft: kgLeft,
          primarySource: primarySource,
          primaryBatch: primaryBatch,
        ),
      );
    }

    snapshotItems.sort((a, b) {
      final cmp = a.kgLeft.compareTo(b.kgLeft);
      if (cmp != 0) return cmp;
      return a.product.name.toLowerCase().compareTo(
        b.product.name.toLowerCase(),
      );
    });

    final recentItems = recentTransactions.take(5).map((tx) {
      final id = tx['id'] as String? ?? '';
      final date = _asDateTime(tx['date'] ?? tx['createdAt']) ?? now;
      final embeddedName = (tx['customerName'] as String?)?.trim();
      final customerId = (tx['customerId'] as String?)?.trim();
      final customerName = (embeddedName != null && embeddedName.isNotEmpty)
          ? embeddedName
          : (customerId != null && customerId.isNotEmpty
                ? (customerNamesById[customerId] ?? 'Customer')
                : 'Walk-in');
      final total = (tx['totalCentavos'] as num?)?.toInt() ?? 0;
      final balance = (tx['balanceCentavos'] as num?)?.toInt() ?? 0;
      final rawStatus = (tx['status'] as String?)?.toLowerCase().trim() ?? '';
      final dueDate = _asDateTime(tx['paymentDueDate'] ?? tx['dueDate']);

      final String status;
      if (_isVoided(tx)) {
        status = 'voided';
      } else if (balance <= 0 || rawStatus == 'paid') {
        status = 'paid';
      } else if (dueDate != null &&
          DateUtils.dateOnly(dueDate).isBefore(todayStart)) {
        status = 'overdue';
      } else {
        status = 'partial';
      }

      return RecentTransactionItem(
        id: id,
        date: date,
        customerName: customerName,
        totalCentavos: total,
        balanceCentavos: balance,
        status: status,
        customerPhotoUrl: customerId != null && customerId.isNotEmpty
            ? customerPhotosById[customerId]
            : null,
      );
    }).toList();

    return DashboardData(
      todaySalesCentavos: todaySalesCentavos,
      yesterdaySalesCentavos: yesterdaySalesCentavos,
      last7DaysSalesCentavos: dailyTotals,
      cashCollectedTodayCentavos:
          todayCheckoutPaidCentavos + todayDebtPaymentsCentavos,
      receivablesCentavos: receivablesCentavos,
      dueTodayCount: dueTodayCount,
      dueTodayAmountCentavos: dueTodayAmountCentavos,
      overdueCount: overdueCount,
      overdueAmountCentavos: overdueAmountCentavos,
      lowStockCount: lowStockCount,
      stockSnapshot: snapshotItems.take(6).toList(),
      recentTransactions: recentItems,
      fetchedAt: now,
      isFromCache: isFromCache,
    );
  }

  static String? _resolveSource(List<InventoryBatch> batches) {
    if (batches.isEmpty) return null;
    final positive = batches.where((b) => b.remainingQuantity > 0).toList();
    final sourceBatches = positive.isNotEmpty ? positive : batches;
    final first = sourceBatches.first.source.trim();
    return first.isEmpty ? null : first;
  }

  static bool _isVoided(Map<String, dynamic> doc) {
    if (doc['isVoided'] == true) return true;
    final status = (doc['status'] as String?)?.toLowerCase().trim();
    return status == 'voided';
  }

  static DateTime? _asDateTime(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}
