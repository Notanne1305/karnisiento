import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/inventory/archived_inventory_screen.dart';
import 'package:karnisiento/screens/products/edit_product_dialog.dart';
import 'package:karnisiento/services/cloudinary_service.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/default_parts.dart';
import 'package:karnisiento/widgets/batch_photo_thumbnail.dart';
import 'package:karnisiento/widgets/product_list_tile.dart';
import 'package:provider/provider.dart';

class _ArchiveService implements InventoryService {
  String? updatedPhoto;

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
    updatedPhoto = photoUrl;
  }

  @override
  Stream<List<Product>> watchActiveProducts() => Stream.value(const []);

  @override
  Stream<List<Product>> watchArchivedProducts() => Stream.value(const []);

  @override
  Stream<List<InventoryBatch>> watchArchivedBatches() => Stream.value(const [
    InventoryBatch(
      id: 'a',
      productId: 'p1',
      quantity: 1,
      remainingQuantity: 1,
      source: 'Own Slaughter',
      costCentavos: 0,
      batchId: 'A',
      isArchived: true,
    ),
    InventoryBatch(
      id: 'b',
      productId: 'p2',
      quantity: 1,
      remainingQuantity: 1,
      source: 'Supplier',
      costCentavos: 0,
      batchId: 'B',
      isArchived: true,
    ),
    InventoryBatch(
      id: 'c',
      productId: 'p3',
      quantity: 1,
      remainingQuantity: 1,
      source: 'Supplier',
      costCentavos: 0,
      batchId: 'B',
      photoUrl: 'https://example.com/b.jpg',
      isArchived: true,
    ),
  ]);

  @override
  Stream<String?> watchLivePigBatchPhoto(String batchCode) =>
      Stream.value(batchCode == 'A' ? 'https://example.com/a.jpg' : null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PhotoUploader implements CloudinaryService {
  @override
  Future<({String url, String publicId})> uploadPartPhoto(XFile image) async =>
      (url: 'https://example.com/updated.jpg', publicId: 'updated');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('editing a default product can replace its picture', (
    tester,
  ) async {
    final service = _ArchiveService();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<InventoryService>.value(value: service),
          Provider<CloudinaryService>.value(value: _PhotoUploader()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: EditProductDialog(
              product: const Product(
                id: 'scut',
                name: 'Scut',
                pricePerKgCentavos: 0,
              ),
              existingNames: {},
              pickImage: (_) async => XFile.fromData(
                base64Decode(
                  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
                ),
                name: 'picture.png',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ProductPhoto), findsOneWidget);
    await tester.ensureVisible(find.text('Change picture'));
    await tester.tap(find.text('Change picture'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose from gallery'));
    await tester.pumpAndSettle();
    expect(find.text('Save Product to upload this picture.'), findsOneWidget);
    await tester.tap(find.text('Save Product'));
    await tester.pumpAndSettle();
    expect(service.updatedPhoto, 'https://example.com/updated.jpg');
  });

  testWidgets('default products use their bundled pictures', (tester) async {
    for (final part in DefaultParts.all) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ProductPhoto(photoUrl: null, name: part.name)),
        ),
      );
      await tester.pumpAndSettle();
      final image = tester.widget<Image>(find.byType(Image));
      expect((image.image as AssetImage).assetName, part.assetImagePath);
    }
  });

  testWidgets('archived groups use entry or registration photos', (
    tester,
  ) async {
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: _ArchiveService(),
        child: const MaterialApp(home: ArchivedInventoryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final photos = tester
        .widgetList<BatchPhotoThumbnail>(find.byType(BatchPhotoThumbnail))
        .map((photo) => photo.photoUrl)
        .toSet();
    expect(
      photos,
      containsAll(['https://example.com/a.jpg', 'https://example.com/b.jpg']),
    );
  });

  test('batch uses documentation URL when photo URL is empty', () {
    final batch = InventoryBatch.fromMap({
      'id': 'batch',
      'photoUrl': '',
      'documentationUrl': 'https://example.com/photo.jpg',
    });
    expect(batch.photoUrl, 'https://example.com/photo.jpg');
  });
}
