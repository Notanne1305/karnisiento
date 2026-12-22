import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/inventory/inventory_batch_details_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('shows the uploaded photo when opening a batch', (tester) async {
    const photoUrl = 'https://example.com/live-pig.jpg';
    const batch = InventoryBatch(
      id: 'lot-1',
      batchId: 'LP-1',
      productId: 'belly',
      quantity: 10,
      remainingQuantity: 10,
      source: 'Own Slaughter',
      costCentavos: 20000,
      costBasisPerKgCentavos: 16500,
      photoUrl: photoUrl,
    );
    const product = Product(
      id: 'belly',
      name: 'Pork Belly',
      pricePerKgCentavos: 28000,
      sellUnit: 'kg',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const InventoryBatchDetailsScreen(
          batchId: 'LP-1',
          batches: [batch],
          products: {'belly': product},
          oldestStockDate: null,
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as NetworkImage).url, photoUrl);
    expect(image.width, 68);
    expect(image.height, 68);
    expect(find.text('Remaining: 10 kg · Cost: ₱165 / kg'), findsOneWidget);

    await tester.tap(find.byTooltip('View batch photo'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byTooltip('Close photo'), findsOneWidget);
  });

  testWidgets('loads an older batch photo from its live pig registration', (
    tester,
  ) async {
    const photoUrl = 'https://example.com/older-live-pig.jpg';
    const batch = InventoryBatch(
      id: 'lot-1',
      batchId: 'LP-1',
      productId: 'belly',
      quantity: 10,
      remainingQuantity: 10,
      source: 'Own Slaughter',
      costCentavos: 20000,
    );
    const product = Product(
      id: 'belly',
      name: 'Pork Belly',
      pricePerKgCentavos: 28000,
      sellUnit: 'kg',
    );
    final service = _BatchPhotoInventoryService(photoUrl);

    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: service,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const InventoryBatchDetailsScreen(
            batchId: 'LP-1',
            batches: [batch],
            products: {'belly': product},
            oldestStockDate: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as NetworkImage).url, photoUrl);
  });

  testWidgets('batch archive action applies to the whole batch group', (
    tester,
  ) async {
    final service = _BatchPhotoInventoryService('https://example.com/pig.jpg');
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
                    builder: (_) => const InventoryBatchDetailsScreen(
                      batchId: 'LP-1',
                      batches: [_BatchPhotoInventoryService.batch],
                      products: {'belly': _BatchPhotoInventoryService.product},
                      oldestStockDate: null,
                    ),
                  ),
                ),
                child: const Text('Open batch'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open batch'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Archive Entire Batch'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Archive Entire Batch'), findsOneWidget);
    expect(find.text('Archive Product from This Batch'), findsNothing);
    await tester.tap(find.text('Archive Entire Batch'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'LP-1');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Archive batch'),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Archive batch'));
    await tester.pumpAndSettle();

    expect(service.archivedBatchGroupCode, 'LP-1');
  });

  testWidgets('depleted batch opens with zero-remaining products', (
    tester,
  ) async {
    const batch = InventoryBatch(
      id: 'lot-1',
      batchId: 'LP-1',
      productId: 'belly',
      quantity: 10,
      remainingQuantity: 0,
      source: 'Own Slaughter',
      costCentavos: 20000,
    );
    const product = Product(
      id: 'belly',
      name: 'Pork Belly',
      pricePerKgCentavos: 28000,
      sellUnit: 'kg',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const InventoryBatchDetailsScreen(
          batchId: 'LP-1',
          batches: [batch],
          products: {'belly': product},
          oldestStockDate: null,
        ),
      ),
    );

    expect(find.text('Depleted'), findsOneWidget);
    expect(find.text('Pork Belly'), findsOneWidget);
    expect(
      find.textContaining('Remaining: 0 kg'),
      findsOneWidget,
    );
  });

  testWidgets('does not show an image for a batch without a photo', (
    tester,
  ) async {
    const batch = InventoryBatch(
      id: 'lot-1',
      batchId: 'LP-1',
      productId: 'belly',
      quantity: 10,
      remainingQuantity: 10,
      source: 'Supplier',
      costCentavos: 20000,
    );
    const product = Product(
      id: 'belly',
      name: 'Pork Belly',
      pricePerKgCentavos: 28000,
      sellUnit: 'kg',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const InventoryBatchDetailsScreen(
          batchId: 'LP-1',
          batches: [batch],
          products: {'belly': product},
          oldestStockDate: null,
        ),
      ),
    );

    expect(find.byType(Image), findsNothing);
  });
}

class _BatchPhotoInventoryService implements InventoryService {
  _BatchPhotoInventoryService(this.photoUrl);

  final String photoUrl;
  String? archivedBatchGroupCode;

  @override
  Stream<List<Product>> watchActiveProducts() => Stream.value(const [product]);

  @override
  Stream<List<InventoryBatch>> watchActiveBatches() =>
      Stream.value(const [batch]);

  @override
  Stream<String?> watchLivePigBatchPhoto(String batchCode) =>
      Stream.value(photoUrl);

  @override
  Future<void> archiveBatchGroup(String batchCode) async {
    archivedBatchGroupCode = batchCode;
  }

  static const batch = InventoryBatch(
    id: 'lot-1',
    batchId: 'LP-1',
    productId: 'belly',
    quantity: 10,
    remainingQuantity: 10,
    source: 'Own Slaughter',
    costCentavos: 20000,
  );
  static const product = Product(
    id: 'belly',
    name: 'Pork Belly',
    pricePerKgCentavos: 28000,
    sellUnit: 'kg',
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
