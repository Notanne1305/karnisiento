import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/models/supplier.dart';
import 'package:karnisiento/screens/slaughter/meat_yield_screen.dart';
import 'package:karnisiento/services/cloudinary_service.dart';
import 'package:karnisiento/screens/inventory/butchered_meat_screen.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/services/live_pig_draft_provider.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/add_product_dialog.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('add product dialog renders from the butchered inventory page', (
    tester,
  ) async {
    final products = StreamController<List<Product>>();
    addTearDown(products.close);
    await tester.pumpWidget(
      Provider<InventoryService>.value(
        value: _FakeInventoryService(products),
        child: const MaterialApp(home: ButcheredMeatScreen()),
      ),
    );
    products.add(const []);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();

    expect(find.text('Add New Product'), findsOneWidget);
    expect(find.text('Product Name'), findsOneWidget);
    expect(find.text('Product picture (optional)'), findsOneWidget);
    expect(find.text('Upload Picture'), findsOneWidget);
    expect(find.text('Quantity (kg)'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('meat yield adds a part without asking for its quantity', (
    tester,
  ) async {
    final products = StreamController<List<Product>>(sync: true);
    addTearDown(products.close);
    final service = _FakeInventoryService(products);
    final draft = LivePigDraftProvider(
      inventoryService: service,
      cloudinaryService: CloudinaryService(),
    );
    draft.currentStep = 3;
    draft.totalBatchCostInput = '0.00';
    addTearDown(draft.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<InventoryService>.value(value: service),
          Provider<CloudinaryService>.value(value: draft.cloudinaryService),
          ChangeNotifierProvider<LivePigDraftProvider>.value(value: draft),
        ],
        child: const MaterialApp(home: MeatYieldScreen()),
      ),
    );
    products.add(const [
      Product(
        id: 'existing',
        name: 'Existing part',
        pricePerKgCentavos: 0,
        sellUnit: 'kg',
      ),
    ]);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add part'));
    await tester.pumpAndSettle();
    expect(find.text('Add New Product'), findsOneWidget);
    expect(find.text('Quantity (kg)'), findsNothing);

    await tester.enterText(find.byType(TextFormField), 'New part');
    await tester.tap(find.text('Save Product'));
    await tester.pumpAndSettle();

    expect(draft.yieldInputs['product-1'], '');
    expect(find.text('Yield (kg)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'saving a name-only product closes safely during a stream update',
    (tester) async {
      final products = StreamController<List<Product>>(sync: true);
      addTearDown(products.close);
      final service = _FakeInventoryService(products);

      await tester.pumpWidget(
        Provider<InventoryService>.value(
          value: service,
          child: MaterialApp(
            home: StreamBuilder<List<Product>>(
              stream: products.stream,
              initialData: const [],
              builder: (context, snapshot) => Scaffold(
                body: Column(
                  children: [
                    Text('Products: ${snapshot.data!.length}'),
                    TextButton(
                      onPressed: () => AddProductDialog.show(context),
                      child: const Text('Open dialog'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open dialog'));
      await tester.pumpAndSettle();
      final dialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(dialog.backgroundColor, AppColors.background);
      await tester.enterText(find.byType(TextFormField).at(0), 'Product');
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('Product picture (optional)'), findsOneWidget);
      expect(find.text('Cost Price (pesos)'), findsNothing);
      expect(find.text('Selling Price per kg (pesos)'), findsNothing);
      await tester.tap(find.text('Upload Picture'));
      await tester.pumpAndSettle();
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Choose from gallery'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Product'));
      await tester.pumpAndSettle();

      expect(find.text('Add New Product'), findsNothing);
      expect(find.text('Products: 1'), findsOneWidget);
      expect(service.createdProduct?.sellUnit, 'kg');
      expect(service.createdProduct?.pricePerKgCentavos, 0);
      expect(service.createdProduct?.costCentavos, 0);
      expect(tester.takeException(), isNull);
    },
  );
}

class _FakeInventoryService implements InventoryService {
  _FakeInventoryService(this._products);

  final StreamController<List<Product>> _products;
  final List<Product> _currentProducts = [];
  Product? createdProduct;

  @override
  Stream<List<Product>> watchActiveProducts() => _products.stream;

  @override
  Stream<List<LivePigRegistration>> watchPendingLivePigRegistrations() =>
      Stream.value(const []);

  @override
  Stream<List<Supplier>> watchSuppliers() =>
      Stream.value(const [Supplier(id: 'supplier-1', name: 'Supplier')]);

  @override
  Future<String> createProduct({
    required String name,
    required int pricePerKgCentavos,
    required int costCentavos,
    required String sellUnit,
    double? avgKgPerPiece,
    double lowStockKg = 5,
    String? photoUrl,
    String? photoPublicId,
  }) async {
    createdProduct = Product(
      id: 'product-1',
      name: name,
      pricePerKgCentavos: pricePerKgCentavos,
      costCentavos: costCentavos,
      sellUnit: sellUnit,
      avgKgPerPiece: avgKgPerPiece,
      photoUrl: photoUrl,
      photoPublicId: photoPublicId,
    );
    _currentProducts.add(createdProduct!);
    _products.add(List<Product>.unmodifiable(_currentProducts));
    return 'product-1';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
