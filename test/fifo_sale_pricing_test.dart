import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/services/fifo_sale_pricing.dart';

void main() {
  const product = Product(id: 'buto', name: 'Buto', pricePerKgCentavos: 40000);
  InventoryBatch lot(String code, int day, double quantity, int price) =>
      InventoryBatch(
        id: code,
        batchId: code,
        productId: product.id,
        quantity: quantity,
        remainingQuantity: quantity,
        source: 'Own Slaughter',
        costCentavos: 0,
        pricePerKgCentavos: price,
        createdAt: DateTime(2026, 12, day),
      );

  test('each dispatched batch uses its own price, oldest first', () {
    final first = lot('LP-20261222-001', 22, 2, 35000);
    final second = lot('LP-20261223-001', 23, 5, 36000);
    final items = fifoSaleItems(
      product: product,
      lots: [second, first],
      quantity: 3,
      fallbackPricePerKg: 40000,
    );
    expect(items.map((i) => (i.lotId, i.quantity, i.pricePerKgCentavos)), [
      ('LP-20261222-001', 2.0, 35000),
      ('LP-20261223-001', 1.0, 36000),
    ]);
    expect(
      items.fold<int>(0, (sum, item) => sum + item.lineTotalCentavos),
      106000,
    );
    final afterFirst = fifoSaleItems(
      product: product,
      lots: [second],
      quantity: 1,
      fallbackPricePerKg: 40000,
    );
    expect(afterFirst.single.pricePerKgCentavos, 36000);
  });

  test('current price and same-day sale use oldest batch price', () {
    final first = InventoryBatch(
      id: 'doc-001',
      batchId: 'LP-20261222-001',
      productId: product.id,
      quantity: 2,
      remainingQuantity: 2,
      source: 'Own Slaughter',
      costCentavos: 0,
      pricePerKgCentavos: 35000,
      createdAt: DateTime(2026, 12, 22, 15),
    );
    final second = InventoryBatch(
      id: 'doc-002',
      batchId: 'LP-20261222-002',
      productId: product.id,
      quantity: 5,
      remainingQuantity: 5,
      source: 'Own Slaughter',
      costCentavos: 0,
      pricePerKgCentavos: 36000,
      createdAt: DateTime(2026, 12, 22, 13),
    );
    expect(fifoCurrentPrice(product, [second, first]), 35000);
    final items = fifoSaleItems(
      product: product,
      lots: [second, first],
      quantity: 3,
      fallbackPricePerKg: 40000,
    );
    expect(items.map((i) => (i.lotId, i.pricePerKgCentavos)), [
      ('doc-001', 35000),
      ('doc-002', 36000),
    ]);
  });

  test('piece lots use their own average weight and price', () {
    const pieces = Product(
      id: 'p',
      name: 'Pieces',
      sellUnit: 'pc',
      avgKgPerPiece: 1,
      pricePerKgCentavos: 40000,
    );
    final lots = [
      InventoryBatch(
        id: 'a',
        productId: 'p',
        quantity: 1,
        remainingQuantity: 1,
        source: 'Supplier',
        costCentavos: 0,
        pricePerKgCentavos: 30000,
        avgKgPerPiece: 2,
        createdAt: DateTime(2026, 12, 1),
      ),
      InventoryBatch(
        id: 'b',
        productId: 'p',
        quantity: 2,
        remainingQuantity: 2,
        source: 'Supplier',
        costCentavos: 0,
        pricePerKgCentavos: 40000,
        avgKgPerPiece: 1.5,
        createdAt: DateTime(2026, 12, 2),
      ),
    ];
    final items = fifoSaleItems(
      product: pieces,
      lots: lots,
      quantity: 2,
      fallbackPricePerKg: 0,
    );
    expect(items.map((i) => i.lineTotalCentavos), [60000, 60000]);
  });
}
