import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/inventory/archived_inventory_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('restores archived product and batch records', (tester) async {
    final service = _FakeInventoryService();
    await tester.pumpWidget(_app(service));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Product archive actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(service.restoredProductId, 'product-1');

    await tester.tap(find.byTooltip('Batch archive actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(service.restoredBatchId, 'batch-1');
  });

  testWidgets('requires typing product name before permanent deletion', (
    tester,
  ) async {
    final service = _FakeInventoryService();
    await tester.pumpWidget(_app(service));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Product archive actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete permanently'));
    await tester.pumpAndSettle();

    final deleteButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Delete permanently'),
    );
    expect(deleteButton.onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Pork Belly');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete permanently'));
    await tester.pumpAndSettle();

    expect(service.deletedProductId, 'product-1');
  });
}

Widget _app(_FakeInventoryService service) => Provider<InventoryService>.value(
  value: service,
  child: MaterialApp(
    theme: buildAppTheme(),
    home: const ArchivedInventoryScreen(),
  ),
);

class _FakeInventoryService implements InventoryService {
  String? restoredProductId;
  String? restoredBatchId;
  String? deletedProductId;

  @override
  Stream<List<Product>> watchActiveProducts() => Stream.value(const []);

  @override
  Stream<List<Product>> watchArchivedProducts() => Stream.value(const [
    Product(
      id: 'product-1',
      name: 'Pork Belly',
      pricePerKgCentavos: 25000,
      isArchived: true,
    ),
  ]);

  @override
  Stream<List<InventoryBatch>> watchArchivedBatches() => Stream.value(const [
    InventoryBatch(
      id: 'batch-1',
      productId: 'product-1',
      quantity: 5,
      remainingQuantity: 5,
      source: 'Supplier',
      costCentavos: 10000,
      batchId: 'AB-20261220-001',
      isArchived: true,
    ),
  ]);

  @override
  Future<void> restoreProduct(String productId) async {
    restoredProductId = productId;
  }

  @override
  Future<void> restoreBatch(String batchId) async {
    restoredBatchId = batchId;
  }

  @override
  Future<void> deleteProduct(String productId) async {
    deletedProductId = productId;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
