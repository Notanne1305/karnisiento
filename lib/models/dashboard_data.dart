import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';

/// Product stock summary displayed on the Home Stock snapshot carousel.
class StockSnapshotItem {
  const StockSnapshotItem({
    required this.product,
    required this.kgLeft,
    this.primarySource,
    this.primaryBatch,
  });

  final Product product;
  final double kgLeft;
  final String? primarySource;
  final InventoryBatch? primaryBatch;

  bool get isLowStock => primaryBatch != null && kgLeft <= product.lowStockKg;

  double get levelRatio {
    if (product.lowStockKg <= 0) return kgLeft > 0 ? 1.0 : 0.0;
    return (kgLeft / (3 * product.lowStockKg)).clamp(0.0, 1.0);
  }
}

/// Compact transaction summary displayed in Home's Recent transactions list.
class RecentTransactionItem {
  const RecentTransactionItem({
    required this.id,
    required this.date,
    required this.customerName,
    required this.totalCentavos,
    required this.balanceCentavos,
    required this.status,
    this.customerPhotoUrl,
  });

  final String id;
  final DateTime date;
  final String customerName;
  final int totalCentavos;
  final int balanceCentavos;
  final String? customerPhotoUrl;

  /// One of `paid`, `partial`, `overdue`, or `voided`.
  final String status;
}

/// Aggregated metrics and lists shown on the Home dashboard.
class DashboardData {
  const DashboardData({
    required this.todaySalesCentavos,
    required this.yesterdaySalesCentavos,
    required this.last7DaysSalesCentavos,
    required this.cashCollectedTodayCentavos,
    required this.receivablesCentavos,
    required this.dueTodayCount,
    required this.dueTodayAmountCentavos,
    required this.overdueCount,
    required this.overdueAmountCentavos,
    required this.lowStockCount,
    required this.stockSnapshot,
    required this.recentTransactions,
    required this.fetchedAt,
    this.isFromCache = false,
  });

  final int todaySalesCentavos;
  final int yesterdaySalesCentavos;
  final List<int> last7DaysSalesCentavos;
  final int cashCollectedTodayCentavos;
  final int receivablesCentavos;
  final int dueTodayCount;
  final int dueTodayAmountCentavos;
  final int overdueCount;
  final int overdueAmountCentavos;
  final int lowStockCount;
  final List<StockSnapshotItem> stockSnapshot;
  final List<RecentTransactionItem> recentTransactions;
  final DateTime fetchedAt;
  final bool isFromCache;

  /// Percentage change vs yesterday, or null when yesterday's sales were 0.
  double? get salesDeltaPercent {
    if (yesterdaySalesCentavos == 0) return null;
    return ((todaySalesCentavos - yesterdaySalesCentavos) /
            yesterdaySalesCentavos) *
        100.0;
  }

  /// Number of active "Needs attention" rows (0 to 3).
  int get attentionRowCount =>
      (dueTodayCount > 0 ? 1 : 0) +
      (overdueCount > 0 ? 1 : 0) +
      (lowStockCount > 0 ? 1 : 0);
}

enum DashboardStatus { loading, data, error }

/// Single immutable state exposed by [DashboardProvider].
class DashboardState {
  const DashboardState._({required this.status, this.data, this.errorMessage});

  const DashboardState.loading({DashboardData? previousData})
    : this._(status: DashboardStatus.loading, data: previousData);

  const DashboardState.data(DashboardData data)
    : this._(status: DashboardStatus.data, data: data);

  const DashboardState.error(String message, {DashboardData? previousData})
    : this._(
        status: DashboardStatus.error,
        errorMessage: message,
        data: previousData,
      );

  final DashboardStatus status;
  final DashboardData? data;
  final String? errorMessage;

  bool get isLoading => status == DashboardStatus.loading;
  bool get hasData => data != null;
  bool get hasError => status == DashboardStatus.error;
}
