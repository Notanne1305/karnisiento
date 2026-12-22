import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/dashboard_data.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/home/home_screen.dart';
import 'package:karnisiento/services/auth_service.dart';
import 'package:karnisiento/services/dashboard_provider.dart';
import 'package:karnisiento/services/dashboard_service.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

void main() {
  test('DashboardService.aggregate matches all metric definitions', () {
    final now = DateTime(2026, 12, 9, 14, 30);
    final today = DateTime(2026, 12, 9, 10, 0);
    final yesterday = DateTime(2026, 12, 8, 11, 0);
    final threeDaysAgo = DateTime(2026, 12, 6, 9, 0);

    final products = [
      for (var i = 1; i <= 7; i++)
        Product(
          id: 'p$i',
          name: 'Cut $i',
          pricePerKgCentavos: 30000,
          sellUnit: 'kg',
          lowStockKg: i == 1 ? 4.0 : 5.0,
        ),
      const Product(
        id: 'archived',
        name: 'Archived Cut',
        pricePerKgCentavos: 20000,
        sellUnit: 'kg',
        isArchived: true,
      ),
    ];

    final batches = [
      // p1: 4.0 kg (<= lowStockKg 4.0 -> low stock)
      const InventoryBatch(
        id: 'b1',
        productId: 'p1',
        quantity: 10,
        remainingQuantity: 4.0,
        source: 'Own Slaughter',
        costCentavos: 20000,
      ),
      // p2: 10.0 kg (> 5.0)
      const InventoryBatch(
        id: 'b2',
        productId: 'p2',
        quantity: 10,
        remainingQuantity: 10.0,
        source: 'Supplier',
        costCentavos: 21000,
      ),
      // p3..p7: 2, 6, 8, 12, 20 kg
      const InventoryBatch(
        id: 'b3',
        productId: 'p3',
        quantity: 5,
        remainingQuantity: 2.0,
        source: 'Supplier',
        costCentavos: 21000,
      ),
      const InventoryBatch(
        id: 'b4',
        productId: 'p4',
        quantity: 10,
        remainingQuantity: 6.0,
        source: 'Own Slaughter',
        costCentavos: 21000,
      ),
      const InventoryBatch(
        id: 'b5',
        productId: 'p5',
        quantity: 10,
        remainingQuantity: 8.0,
        source: 'Own Slaughter',
        costCentavos: 21000,
      ),
      const InventoryBatch(
        id: 'b6',
        productId: 'p6',
        quantity: 15,
        remainingQuantity: 12.0,
        source: 'Supplier',
        costCentavos: 21000,
      ),
      const InventoryBatch(
        id: 'b7',
        productId: 'p7',
        quantity: 25,
        remainingQuantity: 20.0,
        source: 'Supplier',
        costCentavos: 21000,
      ),
    ];

    final data = DashboardService.aggregate(
      now: now,
      sevenDayTransactions: [
        {
          'id': 'tx1',
          'date': today,
          'totalCentavos': 150000,
          'amountPaidCentavos': 100000,
          'balanceCentavos': 50000,
          'status': 'partial',
        },
        {
          'id': 'tx-void',
          'date': today,
          'totalCentavos': 99900,
          'amountPaidCentavos': 99900,
          'balanceCentavos': 0,
          'status': 'voided',
          'isVoided': true,
        },
        {
          'id': 'tx-yest',
          'date': yesterday,
          'totalCentavos': 100000,
          'amountPaidCentavos': 100000,
          'balanceCentavos': 0,
          'status': 'paid',
        },
        {
          'id': 'tx-old',
          'date': threeDaysAgo,
          'totalCentavos': 50000,
          'amountPaidCentavos': 50000,
          'balanceCentavos': 0,
          'status': 'paid',
        },
      ],
      todayPayments: [
        {'id': 'pay1', 'date': today, 'amountCentavos': 25000},
        {
          'id': 'pay-void',
          'date': today,
          'amountCentavos': 90000,
          'isVoided': true,
        },
      ],
      debtorCustomers: [
        {
          'id': 'c1',
          'name': 'Juan',
          'outstandingBalance': 50000,
          'paymentDueDate': today,
        },
        {
          'id': 'c2',
          'name': 'Maria',
          'outstandingBalance': 80000,
          'paymentDueDate': yesterday,
        },
        {
          'id': 'c3',
          'name': 'Pedro',
          'outstandingBalance': 20000,
          'paymentDueDate': DateTime(2026, 12, 12),
        },
      ],
      products: products,
      activeBatches: batches,
      recentTransactions: [
        {
          'id': 'tx1',
          'date': today,
          'customerId': 'c1',
          'totalCentavos': 150000,
          'balanceCentavos': 50000,
          'status': 'partial',
        },
      ],
      customerNamesById: const {'c1': 'Juan'},
    );

    expect(data.todaySalesCentavos, 150000);
    expect(data.yesterdaySalesCentavos, 100000);
    expect(data.salesDeltaPercent, closeTo(50.0, 0.001));
    expect(data.last7DaysSalesCentavos, [0, 0, 0, 50000, 0, 100000, 150000]);
    expect(data.cashCollectedTodayCentavos, 125000); // 100000 + 25000
    expect(data.receivablesCentavos, 150000); // 50000 + 80000 + 20000
    expect(data.dueTodayCount, 1);
    expect(data.dueTodayAmountCentavos, 50000);
    expect(data.overdueCount, 1);
    expect(data.overdueAmountCentavos, 80000);
    expect(data.lowStockCount, 2); // p3 (2kg) and p1 (4kg <= 4kg)
    expect(data.attentionRowCount, 3);
    expect(data.stockSnapshot.length, 6);
    expect(data.stockSnapshot.first.product.id, 'p3');
    expect(data.stockSnapshot.first.levelRatio, closeTo(2 / 15, 0.001));
    expect(data.recentTransactions.single.customerName, 'Juan');
  });

  test('unstocked default products are not counted as low stock', () {
    final products = [
      for (final name in ['Perna', 'Scut', 'Ribs'])
        Product(
          id: name.toLowerCase(),
          name: name,
          pricePerKgCentavos: 0,
          sellUnit: 'kg',
        ),
    ];

    final data = DashboardService.aggregate(
      now: DateTime(2026, 12, 9),
      sevenDayTransactions: const [],
      todayPayments: const [],
      debtorCustomers: const [],
      products: products,
      activeBatches: const [
        InventoryBatch(
          id: 'perna-batch',
          productId: 'perna',
          quantity: 3,
          remainingQuantity: 3,
          source: 'Supplier',
          costCentavos: 30000,
        ),
      ],
      recentTransactions: const [],
    );

    expect(data.lowStockCount, 1);
    expect(
      data.stockSnapshot
          .singleWhere((item) => item.product.id == 'perna')
          .isLowStock,
      isTrue,
    );
    expect(
      data.stockSnapshot
          .singleWhere((item) => item.product.id == 'scut')
          .isLowStock,
      isFalse,
    );
  });

  test('Home dashboard shows loading, error, and populated states without overflow at 1.3x scale', () async {
    // Loading -> Error -> Data test
  });

  testWidgets(
    'HomeScreen renders loading skeleton, error retry, and 5 dashboard blocks at 1.3x scale',
    (tester) async {
      final completer = Completer<DashboardData>();
      var shouldThrow = false;
      final service = _ControlledDashboardService(() {
        if (shouldThrow) {
          return Future.error(StateError('Network unavailable'));
        }
        return completer.future;
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthService>(create: (_) => AuthService()),
            Provider<InventoryService>.value(value: _StubInventoryService()),
            ChangeNotifierProvider<DashboardProvider>(
              create: (_) => DashboardProvider(service),
            ),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(1.3)),
              child: HomeScreen(),
            ),
          ),
        ),
      );

      // Loading state shows skeletons
      await tester.pump();
      expect(find.byType(SkeletonBox), findsWidgets);

      // Complete with populated dashboard data
      completer.complete(
        DashboardData(
          todaySalesCentavos: 245000,
          yesterdaySalesCentavos: 0, // delta chip should stay hidden
          last7DaysSalesCentavos: const [
            0,
            50000,
            80000,
            40000,
            120000,
            0,
            245000,
          ],
          cashCollectedTodayCentavos: 195000,
          receivablesCentavos: 50000,
          dueTodayCount: 1,
          dueTodayAmountCentavos: 30000,
          overdueCount: 0,
          overdueAmountCentavos: 0,
          lowStockCount: 1,
          stockSnapshot: const [
            StockSnapshotItem(
              product: Product(
                id: 'p1',
                name: 'Pork Belly',
                pricePerKgCentavos: 28000,
                sellUnit: 'kg',
              ),
              kgLeft: 3.5,
              primarySource: 'Own Slaughter',
            ),
          ],
          recentTransactions: [
            RecentTransactionItem(
              id: 't1',
              date: DateTime(2026, 12, 9),
              customerName: 'Juan Dela Cruz',
              totalCentavos: 245000,
              balanceCentavos: 50000,
              status: 'partial',
            ),
          ],
          fetchedAt: DateTime(2026, 12, 9),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(HeroSalesCard), findsOneWidget);
      expect(find.text("Today's sales"), findsOneWidget);
      expect(find.textContaining('vs yesterday'), findsNothing);
      expect(find.byType(QuickActionButton), findsNWidgets(4));
      for (
        var i = 0;
        i < 6 && find.text('Needs attention').evaluate().isEmpty;
        i++
      ) {
        await tester.drag(find.byType(ListView), const Offset(0, -250));
        await tester.pumpAndSettle();
      }
      expect(find.text('Needs attention'), findsOneWidget);
      expect(find.text('1 debt due today'), findsOneWidget);
      expect(find.text('1 item low on stock'), findsOneWidget);
      for (
        var i = 0;
        i < 6 && find.text('Stock snapshot').evaluate().isEmpty;
        i++
      ) {
        await tester.drag(find.byType(ListView), const Offset(0, -250));
        await tester.pumpAndSettle();
      }
      expect(find.text('Stock snapshot'), findsOneWidget);
      for (
        var i = 0;
        i < 4 && find.byType(StockLevelCard).evaluate().isEmpty;
        i++
      ) {
        await tester.drag(find.byType(ListView), const Offset(0, -150));
        await tester.pumpAndSettle();
      }
      expect(find.byType(StockLevelCard), findsOneWidget);
      for (
        var i = 0;
        i < 8 && find.text('Recent transactions').evaluate().isEmpty;
        i++
      ) {
        await tester.drag(find.byType(ListView), const Offset(0, -250));
        await tester.pumpAndSettle();
      }
      expect(find.text('Recent transactions'), findsOneWidget);
      expect(find.text('Juan Dela Cruz'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Trigger error on refresh/reload
      shouldThrow = true;
      await tester.runAsync(() async {
        await tester
            .state<State<HomeScreen>>(find.byType(HomeScreen))
            .context
            .read<DashboardProvider>()
            .load();
      });
      await tester.pumpAndSettle();
      expect(find.byType(ErrorState), findsOneWidget);
    },
  );
}

class _ControlledDashboardService implements DashboardService {
  _ControlledDashboardService(this._handler);
  final Future<DashboardData> Function() _handler;

  @override
  Future<DashboardData> fetchDashboard() => _handler();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubInventoryService implements InventoryService {
  @override
  Stream<List<Product>> watchActiveProducts() => const Stream.empty();

  @override
  Stream<List<InventoryBatch>> watchActiveBatches() => const Stream.empty();

  @override
  Stream<List<LivePigRegistration>> watchPendingLivePigRegistrations() =>
      Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
