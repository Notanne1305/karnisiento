import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/dashboard_data.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/customers/customer_list_screen.dart';
import 'package:karnisiento/screens/home/home_screen.dart';
import 'package:karnisiento/screens/inventory/inventory_screen.dart';
import 'package:karnisiento/screens/sales/transaction_history_screen.dart';
import 'package:karnisiento/screens/suppliers/supplier_list_screen.dart';
import 'package:karnisiento/services/auth_service.dart';
import 'package:karnisiento/services/dashboard_provider.dart';
import 'package:karnisiento/services/dashboard_service.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/add_fab.dart';
import 'package:karnisiento/widgets/bottom_nav.dart';
import 'package:provider/provider.dart';

void main() {
  Widget buildShell({
    required Size size,
    InventoryService? inventoryService,
    Widget? home,
  }) {
    final products = StreamController<List<Product>>.broadcast();
    final batches = StreamController<List<InventoryBatch>>.broadcast();
    final service =
        inventoryService ?? _FakeInventoryService(products, batches);

    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthService>(create: (_) => AuthService()),
        Provider<InventoryService>.value(value: service),
        ChangeNotifierProvider<DashboardProvider>(
          create: (_) => DashboardProvider(_FakeDashboardService()),
        ),
      ],
      child: MaterialApp(
        key: UniqueKey(),
        theme: buildAppTheme(),
        routes: {
          '/pos': (_) => const Scaffold(body: Text('POS Route')),
          '/add-customer': (_) =>
              const Scaffold(body: Text('Add Customer Route')),
          '/add-supplier': (_) =>
              const Scaffold(body: Text('Add Supplier Route')),
          '/live-pig': (_) => const Scaffold(body: Text('Live Pig Route')),
          '/butchered-meat': (_) =>
              const Scaffold(body: Text('Butchered Meat Route')),
        },
        home: home ?? const HomeScreen(),
      ),
    );
  }

  for (final size in const [Size(360, 640), Size(411, 914)]) {
    testWidgets(
      'Sales and Customers tabs show AddFab 16px above bottom nav at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(buildShell(size: size));
        await tester.pumpAndSettle();

        // Switch to Sales tab
        await tester.tap(find.text('Sales'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(TransactionHistoryScreen),
            matching: find.byType(IconButton),
          ),
          findsNothing,
        );
        final salesFabFinder = find.byType(FloatingActionButton);
        expect(salesFabFinder, findsOneWidget);

        final salesFab = tester.widget<FloatingActionButton>(salesFabFinder);
        expect(salesFab.tooltip, 'New transaction');
        expect(salesFab.backgroundColor, AppColors.primary);
        expect(salesFab.foregroundColor, AppColors.onPrimary);
        expect(salesFab.shape, const CircleBorder());
        expect(salesFab.elevation, 4);

        final fabRect = tester.getRect(salesFabFinder);
        final navRect = tester.getRect(find.byType(KarniBottomNav));
        expect(fabRect.width, 56);
        expect(fabRect.height, 56);
        expect(size.width - fabRect.right, closeTo(16, 0.5));
        expect(navRect.top - fabRect.bottom, closeTo(16, 0.5));

        // Switch to Customers tab (no Hero tag conflict)
        await tester.tap(find.text('Customers'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(CustomerListScreen),
            matching: find.byType(IconButton),
          ),
          findsNothing,
        );

        final customerFabFinder = find.byType(FloatingActionButton);
        expect(customerFabFinder, findsOneWidget);
        expect(
          tester.widget<FloatingActionButton>(customerFabFinder).tooltip,
          'Add customer',
        );
        final customerFabRect = tester.getRect(customerFabFinder);
        expect(size.width - customerFabRect.right, closeTo(16, 0.5));
        expect(navRect.top - customerFabRect.bottom, closeTo(16, 0.5));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'AddFab hides when keyboard is open and preserves navigation routes',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(buildShell(size: const Size(360, 640)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sales'));
      await tester.pumpAndSettle();
      expect(find.byType(AddFab), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);

      // Simulate opening keyboard
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);

      // Close keyboard and tap Sales FAB -> /pos
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('POS Route'), findsOneWidget);
    },
  );

  testWidgets(
    'Customers, Inventory, and Suppliers FABs navigate and pad lists >= 88px',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Customers list bottom padding & navigation
      await tester.pumpWidget(
        buildShell(
          size: const Size(360, 640),
          home: const CustomerListScreen(),
        ),
      );
      await tester.pumpAndSettle();
      final customerList = tester.widget<ListView>(find.byType(ListView));
      expect(
        (customerList.padding as EdgeInsets).bottom,
        greaterThanOrEqualTo(88),
      );
      await tester.tap(find.byTooltip('Add customer'));
      await tester.pumpAndSettle();
      expect(find.text('Add Customer Route'), findsOneWidget);

      // Transactions list bottom padding
      await tester.pumpWidget(
        buildShell(
          size: const Size(360, 640),
          home: const TransactionHistoryScreen(),
        ),
      );
      await tester.pumpAndSettle();
      final txList = tester.widget<ListView>(find.byType(ListView));
      expect((txList.padding as EdgeInsets).bottom, greaterThanOrEqualTo(88));

      // Suppliers list bottom padding & navigation
      await tester.pumpWidget(
        buildShell(
          size: const Size(360, 640),
          home: const SupplierListScreen(),
        ),
      );
      await tester.pumpAndSettle();
      final supplierList = tester.widget<ListView>(find.byType(ListView));
      expect(
        (supplierList.padding as EdgeInsets).bottom,
        greaterThanOrEqualTo(88),
      );
      await tester.tap(find.byTooltip('Add supplier'));
      await tester.pumpAndSettle();
      expect(find.text('Add Supplier Route'), findsOneWidget);

      // Inventory FAB opens stock source menu
      final products = StreamController<List<Product>>();
      final batches = StreamController<List<InventoryBatch>>();
      addTearDown(() async {
        await products.close();
        await batches.close();
      });
      await tester.pumpWidget(
        buildShell(
          size: const Size(360, 640),
          inventoryService: _FakeInventoryService(products, batches),
          home: const InventoryScreen(),
        ),
      );
      products.add(const [
        Product(
          id: 'p1',
          name: 'Pork Belly',
          pricePerKgCentavos: 28000,
          sellUnit: 'kg',
        ),
      ]);
      batches.add(const [
        InventoryBatch(
          id: 'b1',
          productId: 'p1',
          quantity: 20,
          remainingQuantity: 15,
          source: 'Supplier',
          costCentavos: 22000,
        ),
      ]);
      await tester.pumpAndSettle();

      final invList = tester.widget<ListView>(find.byType(ListView));
      expect((invList.padding as EdgeInsets).bottom, greaterThanOrEqualTo(88));
      await tester.tap(find.byTooltip('Add inventory'));
      await tester.pumpAndSettle();
      expect(find.text('Add New Inventory'), findsOneWidget);
      expect(find.text('Live Pig (Own Slaughter)'), findsOneWidget);
      expect(find.text('Already Butchered (Supplier)'), findsOneWidget);
    },
  );
}

class _FakeInventoryService implements InventoryService {
  _FakeInventoryService(this._products, this._batches);

  final StreamController<List<Product>> _products;
  final StreamController<List<InventoryBatch>> _batches;

  @override
  Stream<List<Product>> watchActiveProducts() => _products.stream;

  @override
  Stream<List<InventoryBatch>> watchActiveBatches() => _batches.stream;

  @override
  Stream<List<LivePigRegistration>> watchPendingLivePigRegistrations() =>
      Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDashboardService implements DashboardService {
  @override
  Future<DashboardData> fetchDashboard() async => DashboardData(
    todaySalesCentavos: 0,
    yesterdaySalesCentavos: 0,
    last7DaysSalesCentavos: const [0, 0, 0, 0, 0, 0, 0],
    cashCollectedTodayCentavos: 0,
    receivablesCentavos: 0,
    dueTodayCount: 0,
    dueTodayAmountCentavos: 0,
    overdueCount: 0,
    overdueAmountCentavos: 0,
    lowStockCount: 0,
    stockSnapshot: const [],
    recentTransactions: const [],
    fetchedAt: DateTime(2026, 12, 9),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
