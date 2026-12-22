import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/products/products_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:provider/provider.dart';

class _FakeInventoryService implements InventoryService {
  _FakeInventoryService({this.batches = const []});

  final List<InventoryBatch> batches;
  final calls = <String>[];
  String? updatedName;

  @override
  Future<String> createProduct({
    required String name,
    required int pricePerKgCentavos,
    required int costCentavos,
    required String sellUnit,
    double? avgKgPerPiece,
    double? lowStockKg,
    String? photoUrl,
    String? photoPublicId,
  }) async {
    calls.add('create:$name');
    return 'new';
  }

  @override
  Future<void> deleteProduct(String productId) async =>
      calls.add('delete:$productId');

  @override
  Stream<List<Product>> watchActiveProducts() => Stream.value(const [
    Product(id: 'p1', name: 'Pork Belly', pricePerKgCentavos: 25000),
  ]);

  @override
  Stream<List<InventoryBatch>> watchActiveBatches() => Stream.value(batches);

  @override
  Stream<List<Product>> watchArchivedProducts() => Stream.value(const [
    Product(
      id: 'p2',
      name: 'Archived cut',
      pricePerKgCentavos: 10000,
      isArchived: true,
    ),
  ]);

  @override
  Future<void> updateProduct({
    required String productId,
    required String name,
    required int pricePerKgCentavos,
    required double lowStockKg,
    double? avgKgPerPiece,
    String? photoUrl,
    String? photoPublicId,
    bool removePhoto = false,
  }) async {
    calls.add('edit:$productId');
    updatedName = name;
  }

  @override
  Future<void> archiveProduct(String productId) async =>
      calls.add('archive:$productId');

  @override
  Future<void> restoreProduct(String productId) async =>
      calls.add('restore:$productId');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('product catalog supports editing and archiving', (tester) async {
    final service = _FakeInventoryService();
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: service,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const ProductsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pork Belly'), findsOneWidget);
    await tester.tap(find.text('Add Product'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'New cut');
    await tester.tap(find.text('Save Product'));
    await tester.pumpAndSettle();
    expect(service.calls, contains('create:New cut'));
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Pork Shoulder');
    await tester.tap(find.text('Save Product'));
    await tester.pumpAndSettle();
    expect(service.updatedName, 'Pork Shoulder');
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(service.calls, containsAll(['edit:p1', 'archive:p1']));
    expect(find.text('Archived'), findsNothing);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete permanently'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Pork Belly');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(service.calls, contains('delete:p1'));
  });

  testWidgets('product catalog shows the oldest batch price', (tester) async {
    final service = _FakeInventoryService(
      batches: [
        InventoryBatch(
          id: 'doc-002',
          batchId: 'LP-20261222-002',
          productId: 'p1',
          quantity: 2,
          remainingQuantity: 2,
          source: 'Own Slaughter',
          costCentavos: 0,
          pricePerKgCentavos: 27000,
          createdAt: DateTime(2026, 12, 22, 13),
        ),
        InventoryBatch(
          id: 'doc-001',
          batchId: 'LP-20261222-001',
          productId: 'p1',
          quantity: 2,
          remainingQuantity: 2,
          source: 'Own Slaughter',
          costCentavos: 0,
          pricePerKgCentavos: 25500,
          createdAt: DateTime(2026, 12, 22, 15),
        ),
      ],
    );
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: service,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const ProductsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('₱255.00 / kg'), findsOneWidget);
  });
}
