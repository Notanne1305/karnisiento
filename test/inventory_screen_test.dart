import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/inventory_log.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/models/supplier.dart';
import 'package:karnisiento/screens/inventory/butchered_meat_screen.dart';
import 'package:karnisiento/screens/inventory/inventory_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/services/inventory_stock_provider.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('search survives view switching at large text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _FakeInventoryService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: service,
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: const InventoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Pork');
    await tester.tap(find.text('Batches'));
    await tester.pumpAndSettle();
    expect(find.text('Pork'), findsOneWidget);
    expect(find.text('Pending live pig batches'), findsNothing);
    await tester.tap(find.text('Stock'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Out of stock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Out of stock'));
    await tester.pumpAndSettle();
    expect(find.text('No matching products'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('supplier delivery saves each selected product entry', (
    tester,
  ) async {
    final service = _FakeInventoryService();
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: service,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const ButcheredMeatScreen(),
                  ),
                ),
                child: const Text('Open supplier delivery'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open supplier delivery'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ChoiceChip).at(0));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(ChoiceChip).at(1));
    await tester.tap(find.byType(ChoiceChip).at(1));
    await tester.pumpAndSettle();
    expect(find.text('Quantity (kg)'), findsNWidgets(2));

    await tester.enterText(find.byType(TextField).at(0), '5');
    await tester.enterText(find.byType(TextField).at(1), '200');
    await tester.enterText(find.byType(TextField).at(2), '3');
    await tester.enterText(find.byType(TextField).at(3), '150');
    await tester.scrollUntilVisible(
      find.text('Continue to Selling Prices'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Continue to Selling Prices'));
    await tester.pumpAndSettle();
    expect(find.text('Step 2 of 2 · Set selling prices'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), '300');
    await tester.enterText(find.byType(TextField).at(1), '250');
    await tester.scrollUntilVisible(
      find.text('Expected Sales'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Expected Sales'), findsOneWidget);
    expect(find.text('₱2,250'), findsOneWidget);
    expect(find.text('Batch Cost'), findsOneWidget);
    expect(find.text('₱1,450'), findsOneWidget);
    expect(find.text('₱800 · 35.6%'), findsOneWidget);
    await tester.tap(find.text('Save Stock'));
    await tester.pumpAndSettle();

    expect(service.receivedEntries, hasLength(2));
    expect(
      service.receivedEntries!.map((entry) => entry.productId),
      containsAll(['belly', 'ribs']),
    );
    expect(
      service.receivedEntries!.map((entry) => entry.quantity),
      containsAll([5, 3]),
    );
    expect(
      service.receivedEntries!.map((entry) => entry.pricePerKgCentavos),
      containsAll([30000, 25000]),
    );
    expect(
      service.receivedEntries!.map((entry) => entry.costBasisPerKgCentavos),
      containsAll([20000, 15000]),
    );
    expect(service.receivedReferenceId, 'AB-20261220-001');
    expect(service.receivedStockBatchId, 'AB-20261220-001');
  });

  testWidgets('butchered stock photo is optional and offers photo sources', (
    tester,
  ) async {
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: _FakeInventoryService(),
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const ButcheredMeatScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Delivery photo (optional)'), findsOneWidget);
    await tester.tap(find.text('Upload Photo'));
    await tester.pumpAndSettle();
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Choose from gallery'), findsOneWidget);
  });

  testWidgets('select all selects every catalog product for delivery', (
    tester,
  ) async {
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: _FakeInventoryService(),
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const ButcheredMeatScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Select All'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .where((chip) => chip.selected),
      hasLength(3),
    );
  });

  testWidgets(
    'inventory stock is grouped by product and opens its oldest lots first',
    (tester) async {
      final service = _FakeInventoryService();
      await tester.pumpWidget(
        Provider<InventoryService>.value(
          value: service,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const InventoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Supplier'), findsOneWidget);
      expect(find.text('Own Slaughter'), findsOneWidget);
      expect(find.text('Pork Belly'), findsOneWidget);
      expect(find.text('20.0 kg'), findsOneWidget);
      await tester.tap(find.text('Pork Belly'));
      await tester.pumpAndSettle();
      final oldestBatch = find.text('LP-OLD');
      final newerBatch = find.text('LP-NEW');
      expect(oldestBatch, findsOneWidget);
      expect(newerBatch, findsOneWidget);
      expect(
        tester.getTopLeft(oldestBatch).dy,
        lessThan(tester.getTopLeft(newerBatch).dy),
      );
      expect(find.text('Selling next'), findsOneWidget);
    },
  );

  testWidgets('inventory batch tile falls back to the product photo', (
    tester,
  ) async {
    const photoUrl = 'https://example.com/pork-belly.png';
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: _FakeInventoryService(bellyPhotoUrl: photoUrl),
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const InventoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is NetworkImage &&
            (widget.image as NetworkImage).url == photoUrl,
      ),
      findsAtLeastNWidgets(1),
    );
  });

  testWidgets(
    'editing a part price updates the batch details screen when returning',
    (tester) async {
      final service = _FakeInventoryService();
      addTearDown(service.dispose);
      await tester.pumpWidget(
        Provider<InventoryService>.value(
          value: service,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const InventoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Batches'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('LP-OLD'));
      await tester.pumpAndSettle();
      expect(find.text('₱250 / kg'), findsOneWidget);

      await tester.tap(find.text('Pork Belly'));
      await tester.pumpAndSettle();
      expect(find.text('Selling price: ₱250 / kg'), findsOneWidget);

      await tester.tap(find.text('Edit Price'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '295.50');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Selling price: ₱295.50 / kg'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('₱295.50 / kg'), findsOneWidget);
      expect(find.text('₱250 / kg'), findsNothing);

      await tester.tap(find.text('Pork Belly'));
      await tester.pumpAndSettle();
      expect(find.text('Selling price: ₱295.50 / kg'), findsOneWidget);
    },
  );

  testWidgets('supplier filter shows supplier inventory batches', (
    tester,
  ) async {
    final service = _FakeInventoryService()..addSupplierBatch();
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: service,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const InventoryScreen(
            arguments: InventoryArguments(
              view: InventoryView.batches,
              filter: 'Supplier',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AB-SUPPLIER'), findsOneWidget);
    expect(find.text('LP-OLD'), findsNothing);
  });

  testWidgets('depleted batches are hidden from All and shown under Depleted', (
    tester,
  ) async {
    final service = _FakeInventoryService()..addDepletedBatch();
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: service,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const InventoryScreen(
            arguments: InventoryArguments(
              view: InventoryView.batches,
              filter: 'All',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('LP-OLD'), findsOneWidget);
    expect(find.text('LP-DONE'), findsNothing);

    await tester.ensureVisible(find.text('Depleted'));
    await tester.tap(find.text('Depleted'));
    await tester.pumpAndSettle();

    expect(find.text('LP-DONE'), findsOneWidget);
    expect(find.text('LP-OLD'), findsNothing);
  });
}

class _FakeInventoryService implements InventoryService {
  _FakeInventoryService({this.bellyPhotoUrl});

  final String? bellyPhotoUrl;

  final List<InventoryBatch> _batches = [
    InventoryBatch(
      id: 'old-belly',
      batchId: 'LP-OLD',
      productId: 'belly',
      quantity: 10,
      remainingQuantity: 8,
      source: 'Own Slaughter',
      costCentavos: 20000,
      pricePerKgCentavos: 25000,
      createdAt: DateTime(2026, 12, 1),
    ),
    InventoryBatch(
      id: 'old-ribs',
      batchId: 'LP-OLD',
      productId: 'ribs',
      quantity: 5,
      remainingQuantity: 5,
      source: 'Own Slaughter',
      costCentavos: 18000,
      pricePerKgCentavos: 24000,
      createdAt: DateTime(2026, 12, 1),
    ),
    InventoryBatch(
      id: 'new-belly',
      batchId: 'LP-NEW',
      productId: 'belly',
      quantity: 12,
      remainingQuantity: 12,
      source: 'Own Slaughter',
      costCentavos: 22000,
      pricePerKgCentavos: 28000,
      createdAt: DateTime(2026, 12, 10),
    ),
    InventoryBatch(
      id: 'new-shoulder',
      batchId: 'LP-NEW',
      productId: 'shoulder',
      quantity: 6,
      remainingQuantity: 6,
      source: 'Own Slaughter',
      costCentavos: 21000,
      pricePerKgCentavos: 26000,
      createdAt: DateTime(2026, 12, 10),
    ),
  ];

  final _batchesController = StreamController<List<InventoryBatch>>.broadcast();
  List<StockReceiptEntry>? receivedEntries;
  String? receivedReferenceId;
  String? receivedStockBatchId;

  void dispose() {
    _batchesController.close();
  }

  @override
  Future<void> ensureDefaultParts() async {}

  void addSupplierBatch() {
    _batches.add(
      InventoryBatch(
        id: 'supplier-batch',
        batchId: 'AB-SUPPLIER',
        productId: 'belly',
        quantity: 3,
        remainingQuantity: 3,
        source: 'Supplier',
        costCentavos: 10000,
      ),
    );
  }

  void addDepletedBatch() {
    _batches.addAll([
      InventoryBatch(
        id: 'done-belly',
        batchId: 'LP-DONE',
        productId: 'belly',
        quantity: 4,
        remainingQuantity: 0,
        source: 'Own Slaughter',
        costCentavos: 10000,
      ),
      InventoryBatch(
        id: 'done-ribs',
        batchId: 'LP-DONE',
        productId: 'ribs',
        quantity: 2,
        remainingQuantity: 0,
        source: 'Own Slaughter',
        costCentavos: 8000,
      ),
    ]);
  }

  @override
  Stream<List<Product>> watchActiveProducts() => Stream.value([
    Product(
      id: 'belly',
      name: 'Pork Belly',
      pricePerKgCentavos: 28000,
      sellUnit: 'kg',
      photoUrl: bellyPhotoUrl,
    ),
    Product(
      id: 'ribs',
      name: 'Pork Ribs',
      pricePerKgCentavos: 24000,
      sellUnit: 'kg',
    ),
    Product(
      id: 'shoulder',
      name: 'Pork Shoulder',
      pricePerKgCentavos: 26000,
      sellUnit: 'kg',
    ),
  ]);

  @override
  Stream<List<Supplier>> watchSuppliers() =>
      Stream.value(const [Supplier(id: 'supplier-1', name: 'Supplier 1')]);

  @override
  Future<String> nextAlreadyButcheredBatchCode(
    DateTime date, {
    required String fallbackCode,
  }) async => 'AB-20261220-001';

  @override
  Future<List<String>> receiveStockEntries({
    required List<StockReceiptEntry> entries,
    required String source,
    required String reason,
    String? referenceId,
    String? completeRegistrationId,
    Map<String, dynamic>? completionFields,
    String? stockBatchId,
    String? photoUrl,
    String? photoPublicId,
  }) async {
    receivedEntries = entries;
    receivedReferenceId = referenceId;
    receivedStockBatchId = stockBatchId;
    return List.generate(entries.length, (index) => 'batch-$index');
  }

  @override
  Stream<List<InventoryBatch>> watchActiveBatches() async* {
    yield List<InventoryBatch>.unmodifiable(_batches);
    yield* _batchesController.stream;
  }

  @override
  Stream<({List<InventoryBatch> lots, bool isFromCache})> watchStockLots() =>
      watchActiveBatches().map(
        (lots) => (
          lots: lots.where((lot) => lot.remainingQuantity > 0).toList(),
          isFromCache: false,
        ),
      );

  @override
  Stream<List<InventoryLog>> watchInventoryLogs({
    String? productId,
    String? batchId,
  }) => Stream.value(const []);

  @override
  Future<void> updateLotSellingPrice({
    required String batchId,
    required int pricePerKgCentavos,
    required String reason,
    String? note,
  }) async {
    final index = _batches.indexWhere((batch) => batch.id == batchId);
    if (index == -1) throw StateError('The stock lot no longer exists.');
    final existing = _batches[index];
    _batches[index] = InventoryBatch(
      id: existing.id,
      batchId: existing.batchId,
      productId: existing.productId,
      quantity: existing.quantity,
      remainingQuantity: existing.remainingQuantity,
      source: existing.source,
      costCentavos: existing.costCentavos,
      unit: existing.unit,
      supplierId: existing.supplierId,
      deliveryDate: existing.deliveryDate,
      referenceId: existing.referenceId,
      isArchived: existing.isArchived,
      createdAt: existing.createdAt,
      updatedAt: existing.updatedAt,
      updatedByUserId: existing.updatedByUserId,
      pricePerKgCentavos: pricePerKgCentavos,
      costBasisPerKgCentavos: existing.costBasisPerKgCentavos,
      priceHistory: existing.priceHistory,
    );
    _batchesController.add(List<InventoryBatch>.unmodifiable(_batches));
  }

  @override
  Stream<List<LivePigRegistration>> watchPendingLivePigRegistrations() =>
      Stream.value(const []);

  @override
  Stream<String?> watchLivePigBatchPhoto(String batchCode) =>
      batchCode.isEmpty ? Stream.value(null) : Stream.value(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
