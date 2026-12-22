import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/inventory/product_stock_details_screen.dart';
import 'package:karnisiento/services/inventory_stock_provider.dart';
import 'package:karnisiento/widgets/inventory_view_cards.dart';
import 'package:karnisiento/widgets/status_pill.dart';

InventoryBatch lot(
  String id,
  double quantity,
  int price,
  int day, {
  String source = 'Own Slaughter',
  String? supplierId,
  String? batchId,
  double? average,
  String? photoUrl,
}) => InventoryBatch(
  id: id,
  productId: 'p',
  quantity: quantity,
  remainingQuantity: quantity,
  source: source,
  costCentavos: 0,
  pricePerKgCentavos: price,
  createdAt: DateTime(2026, 12, day),
  supplierId: supplierId,
  batchId: batchId,
  avgKgPerPiece: average,
  photoUrl: photoUrl,
);

void main() {
  const pork = Product(id: 'p', name: 'Pork Belly', pricePerKgCentavos: 35000);
  final first = lot('a', 8, 35000, 21, batchId: 'LP-20261221-001');
  final second = lot('b', 4, 36000, 22, source: 'Supplier', supplierId: 's');

  test('stock totals, threshold boundaries and FIFO order', () {
    final ordered = [second, first]..sort(compareStockLots);
    expect(ordered.first.id, 'a');
    final stock = ProductStock(pork, ordered);
    expect(stock.quantity, 12);
    expect(stock.status, StockStatus.healthy);
    expect(stockTotal(stock), '12.0 kg');
    final afterSale = ProductStock(pork, [second]);
    expect(afterSale.status, StockStatus.low);
    expect(afterSale.level, closeTo(4 / 15, 0.001));
    expect(lotUnitPrice(second, pork), 36000);
    expect(
      ProductStock(pork, [lot('c', 5, 35000, 23)]).status,
      StockStatus.low,
    );
    expect(const ProductStock(pork, []).status, StockStatus.out);
  });

  test('piece stock uses each lot average and displays per-piece price', () {
    const ulo = Product(
      id: 'p',
      name: 'Ulo',
      sellUnit: 'pc',
      pricePerKgCentavos: 50000,
      avgKgPerPiece: 0.9,
    );
    final stock = ProductStock(ulo, [lot('a', 3, 50000, 21, average: 0.9)]);
    expect(ulo.lowStockKg, 2);
    expect(stockTotal(stock), '3 pcs · 2.7 kg');
    expect(lotUnitPrice(stock.lots.first, ulo), 45000);
  });

  testWidgets('stock cards show next price, sources and low status', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryStockCard(
            item: ProductStock(pork, [first, second]),
            suppliers: const {'s': 'Jonathan'},
            onTap: () => tapped = true,
          ),
        ),
      ),
    );
    expect(find.text('12.0 kg'), findsOneWidget);
    expect(find.text('₱350/kg'), findsOneWidget);
    expect(find.text('2 lots'), findsOneWidget);
    expect(find.text('LP-20261221-001 · 8.0 kg'), findsOneWidget);
    expect(find.text('Jonathan · Dec 22 · 4.0 kg'), findsOneWidget);
    expect(find.text('Low stock'), findsNothing);
    await tester.tap(find.text('Pork Belly'));
    expect(tapped, isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryStockCard(
            item: ProductStock(pork, [second]),
            suppliers: const {'s': 'Jonathan'},
            onTap: () {},
          ),
        ),
      ),
    );
    expect(find.text('4.0 kg'), findsOneWidget);
    expect(find.text('₱360/kg'), findsOneWidget);
    expect(find.text('Low stock'), findsOneWidget);
  });

  testWidgets('batch cards show consistent source pills and thumbnails', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryBatchCard(
            code: 'LP-1',
            lots: [lot('a', 8, 35000, 21, batchId: 'LP-1')],
            products: const {'p': pork},
            onTap: () {},
          ),
        ),
      ),
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is StatusPill &&
            widget.status == StatusKind.ownSlaughter &&
            widget.label == 'Own Slaughter',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Icon && widget.icon == Icons.kitchen_outlined,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName == 'assets/live_pig.png',
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryBatchCard(
            code: 'AB-1',
            lots: [
              lot(
                'b',
                4,
                36000,
                22,
                source: 'Supplier',
                photoUrl: 'https://example.com/delivery.jpg',
              ),
            ],
            products: const {'p': pork},
            onTap: () {},
          ),
        ),
      ),
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is StatusPill &&
            widget.status == StatusKind.supplier &&
            widget.label == 'Supplier',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is NetworkImage &&
            (widget.image as NetworkImage).url ==
                'https://example.com/delivery.jpg',
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryBatchCard(
            code: 'AB-2',
            lots: [lot('c', 4, 36000, 23, source: 'Supplier')],
            products: const {'p': pork},
            onTap: () {},
          ),
        ),
      ),
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/butchered_pig.png',
      ),
      findsOneWidget,
    );
  });
}
