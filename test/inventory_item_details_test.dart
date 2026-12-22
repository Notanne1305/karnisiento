import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/inventory_log.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/inventory/inventory_item_details_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('shows the selected batch cost per kilogram', (tester) async {
    const product = Product(
      id: 'belly',
      name: 'Pork Belly',
      pricePerKgCentavos: 28000,
      costCentavos: 0,
      sellUnit: 'kg',
    );
    const batch = InventoryBatch(
      id: 'lot-1',
      batchId: 'AB-1',
      productId: 'belly',
      quantity: 10,
      remainingQuantity: 10,
      source: 'Supplier',
      costCentavos: 20000,
      costBasisPerKgCentavos: 18500,
    );

    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: _FakeInventoryService(),
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const InventoryItemDetailsScreen(
            product: product,
            batch: batch,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cost price: ₱185 / kg'), findsOneWidget);
  });

  testWidgets('archiving a product only archives its current batch entry', (
    tester,
  ) async {
    final service = _FakeInventoryService();
    const product = Product(
      id: 'belly',
      name: 'Pork Belly',
      pricePerKgCentavos: 28000,
    );
    const batch = InventoryBatch(
      id: 'lot-1',
      batchId: 'AB-1',
      productId: 'belly',
      quantity: 10,
      remainingQuantity: 10,
      source: 'Supplier',
      costCentavos: 20000,
    );

    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: service,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const InventoryItemDetailsScreen(
            product: product,
            batch: batch,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Archive Product from This Batch'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Archive Product from This Batch'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Pork Belly');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Archive'))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Archive'));
    await tester.pumpAndSettle();

    expect(service.archivedBatchId, 'lot-1');
    expect(service.archivedProductId, isNull);
  });

  testWidgets('editing price updates the selected stock lot', (tester) async {
    final service = _FakeInventoryService();
    const product = Product(
      id: 'belly',
      name: 'Pork Belly',
      pricePerKgCentavos: 28000,
      sellUnit: 'kg',
    );
    const batch = InventoryBatch(
      id: 'lot-1',
      batchId: 'LP-1',
      productId: 'belly',
      quantity: 10,
      remainingQuantity: 10,
      source: 'Own Slaughter',
      costCentavos: 20000,
      pricePerKgCentavos: 25000,
    );

    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: service,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const InventoryItemDetailsScreen(
            product: product,
            batch: batch,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit Price'));
    await tester.pumpAndSettle();
    final priceField = tester.widget<TextFormField>(find.byType(TextFormField));
    expect(priceField.controller!.text, '250.00');
    await tester.enterText(find.byType(TextFormField), '275.50');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(service.updatedBatchId, 'lot-1');
    expect(service.updatedPriceCentavos, 27550);
    expect(service.updatedReason, 'Manual price edit');
    expect(service.watchInventoryLogsCalls, 1);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Selling price: ₱275.50 / kg'), findsOneWidget);
    expect(find.text('Price Adjustment History'), findsOneWidget);
    expect(find.text('Manual price edit'), findsOneWidget);
    expect(find.text('₱275.50 / kg'), findsOneWidget);
  });

  testWidgets('renders price adjustment history with deltas newest first', (
    tester,
  ) async {
    final service = _FakeInventoryService();
    const product = Product(
      id: 'belly',
      name: 'Pork Belly',
      pricePerKgCentavos: 28000,
      sellUnit: 'kg',
    );
    final batch = InventoryBatch(
      id: 'lot-1',
      batchId: 'LP-1',
      productId: 'belly',
      quantity: 10,
      remainingQuantity: 10,
      source: 'Own Slaughter',
      costCentavos: 20000,
      pricePerKgCentavos: 26500,
      priceHistory: [
        {
          'pricePerKgCentavos': 25000,
          'changedAt': DateTime(2026, 12, 18, 9, 0),
          'reason': 'Initial',
        },
        {
          'pricePerKgCentavos': 28000,
          'changedAt': DateTime(2026, 12, 18, 14, 0),
          'reason': 'Holiday markup',
          'note': 'Weekend demand',
        },
        {
          'pricePerKgCentavos': 26500,
          'changedAt': DateTime(2026, 12, 19, 8, 30),
          'reason': 'Manual price edit',
        },
      ],
    );

    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: service,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: InventoryItemDetailsScreen(product: product, batch: batch),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Price Adjustment History'), findsOneWidget);
    expect(find.text('Manual price edit'), findsOneWidget);
    expect(find.text('Holiday markup'), findsOneWidget);
    expect(find.text('Initial'), findsOneWidget);
    expect(find.text('-₱15'), findsOneWidget);
    expect(find.text('+₱30'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Manual price edit')).dy,
      lessThan(tester.getTopLeft(find.text('Holiday markup')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Holiday markup')).dy,
      lessThan(tester.getTopLeft(find.text('Initial')).dy),
    );
  });

  testWidgets(
    'caps price and stock history previews at 3 items and opens See all',
    (tester) async {
      final service = _FakeInventoryService(
        logs: [
          InventoryLog(
            id: 'log-4',
            batchId: 'lot-1',
            productId: 'belly',
            type: InventoryLogType.adjustment,
            quantity: -0.5,
            reason: 'Stock Log 4',
            timestamp: DateTime(2026, 12, 19, 12, 0),
            userId: 'u1',
          ),
          InventoryLog(
            id: 'log-3',
            batchId: 'lot-1',
            productId: 'belly',
            type: InventoryLogType.outStock,
            quantity: 1.5,
            reason: 'Stock Log 3',
            timestamp: DateTime(2026, 12, 19, 11, 0),
            userId: 'u1',
          ),
          InventoryLog(
            id: 'log-2',
            batchId: 'lot-1',
            productId: 'belly',
            type: InventoryLogType.adjustment,
            quantity: -1.0,
            reason: 'Stock Log 2',
            timestamp: DateTime(2026, 12, 19, 10, 0),
            userId: 'u1',
          ),
          InventoryLog(
            id: 'log-1',
            batchId: 'lot-1',
            productId: 'belly',
            type: InventoryLogType.inStock,
            quantity: 10,
            reason: 'Stock Log 1',
            timestamp: DateTime(2026, 12, 19, 9, 0),
            userId: 'u1',
          ),
        ],
      );
      const product = Product(
        id: 'belly',
        name: 'Pork Belly',
        pricePerKgCentavos: 28000,
        sellUnit: 'kg',
      );
      final batch = InventoryBatch(
        id: 'lot-1',
        batchId: 'LP-1',
        productId: 'belly',
        quantity: 10,
        remainingQuantity: 7,
        source: 'Own Slaughter',
        costCentavos: 20000,
        pricePerKgCentavos: 29000,
        priceHistory: [
          {
            'pricePerKgCentavos': 25000,
            'changedAt': DateTime(2026, 12, 18, 9, 0),
            'reason': 'Price Edit 1',
          },
          {
            'pricePerKgCentavos': 26000,
            'changedAt': DateTime(2026, 12, 18, 10, 0),
            'reason': 'Price Edit 2',
          },
          {
            'pricePerKgCentavos': 27000,
            'changedAt': DateTime(2026, 12, 18, 11, 0),
            'reason': 'Price Edit 3',
          },
          {
            'pricePerKgCentavos': 29000,
            'changedAt': DateTime(2026, 12, 18, 12, 0),
            'reason': 'Price Edit 4',
          },
        ],
      );

      await tester.pumpWidget(
        Provider<InventoryService>.value(
          value: service,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: InventoryItemDetailsScreen(product: product, batch: batch),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Price Edit 4'), findsOneWidget);
      expect(find.text('Price Edit 3'), findsOneWidget);
      expect(find.text('Price Edit 2'), findsOneWidget);
      expect(find.text('Price Edit 1'), findsNothing);

      final seeAllButtons = find.text('See all');
      expect(seeAllButtons.first, findsOneWidget);

      await tester.tap(seeAllButtons.first);
      await tester.pumpAndSettle();
      expect(find.text('Price Edit 1'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Stock Log 2'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Stock Log 4'), findsOneWidget);
      expect(find.text('Stock Log 3'), findsOneWidget);
      expect(find.text('Stock Log 2'), findsOneWidget);
      expect(find.text('Stock Log 1'), findsNothing);

      await tester.ensureVisible(seeAllButtons.last);
      await tester.tap(seeAllButtons.last);
      await tester.pumpAndSettle();
      expect(find.text('Stock Log 1'), findsOneWidget);
    },
  );
}

class _FakeInventoryService implements InventoryService {
  _FakeInventoryService({this.logs = const []});

  final List<InventoryLog> logs;
  int watchInventoryLogsCalls = 0;
  String? updatedBatchId;
  int? updatedPriceCentavos;
  String? updatedReason;
  String? archivedBatchId;
  String? archivedProductId;

  @override
  Stream<List<InventoryLog>> watchInventoryLogs({
    String? productId,
    String? batchId,
  }) {
    watchInventoryLogsCalls++;
    return Stream.value(logs);
  }

  @override
  Future<void> updateLotSellingPrice({
    required String batchId,
    required int pricePerKgCentavos,
    required String reason,
    String? note,
  }) async {
    updatedBatchId = batchId;
    updatedPriceCentavos = pricePerKgCentavos;
    updatedReason = reason;
  }

  @override
  Future<void> archiveBatch(String batchId) async {
    archivedBatchId = batchId;
  }

  @override
  Future<void> archiveProduct(String productId) async {
    archivedProductId = productId;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
