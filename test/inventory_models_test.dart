import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/inventory_log.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/models/stock_adjustment.dart';
import 'package:karnisiento/models/transaction.dart';
import 'package:karnisiento/services/live_pig_draft_provider.dart';
import 'package:karnisiento/services/pricing_service.dart';
import 'package:karnisiento/services/sales_service.dart';

void main() {
  test('live pig money inputs convert to integer centavos', () {
    expect(LivePigDraftProvider.parseCentavos('18.25'), 1825);
    expect(LivePigDraftProvider.parseCentavos('.5'), 50);
    expect(LivePigDraftProvider.parseCentavos('18.256'), isNull);
  });

  test('live pig registration preserves batch status and purchase date', () {
    final registration = LivePigRegistration.fromMap({
      'id': 'registration-1',
      'batchCode': 'LP-20261211-ABC123',
      'purchaseDate': DateTime(2026, 12, 11),
      'liveWeightKg': 95.5,
      'purchaseCostCentavos': 1800000,
      'supplierId': 'farm-1',
      'status': 'pending',
      'documentationUrl': 'https://example.com/pig.jpg',
    });

    expect(registration.id, 'registration-1');
    expect(registration.batchCode, 'LP-20261211-ABC123');
    expect(registration.purchaseDate, DateTime(2026, 12, 11));
    expect(registration.status, 'pending');
    expect(registration.documentationUrl, 'https://example.com/pig.jpg');
  });

  test('live pig draft restores its saved step and entered text fields', () {
    final registration = LivePigRegistration.fromMap({
      'id': 'registration-2',
      'batchCode': 'LP-20261213-007',
      'purchaseDate': DateTime(2026, 12, 13),
      'liveWeightKg': 95.5,
      'purchaseCostCentavos': 1800000,
      'supplierId': 'farm-1',
      'status': 'pending',
      'currentStep': 3,
      'draftFields': {
        'liveWeightInput': '95.50',
        'purchaseCostInput': '18000.00',
        'yield:belly': '12.25',
      },
    });

    expect(registration.currentStep, 3);
    expect(registration.draftFields['liveWeightInput'], '95.50');
    expect(registration.draftFields['yield:belly'], '12.25');
    expect(
      LivePigRegistration.fromMap({
        ...registration.toMap(),
        'id': registration.id,
      }).draftFields,
      registration.draftFields,
    );
  });

  test('catalog product pricing is separate from batch stock', () {
    const product = Product(
      id: 'belly',
      name: 'Pork Belly',
      pricePerKgCentavos: 28000,
      costCentavos: 23000,
      sellUnit: 'kg',
    );
    final batch = InventoryBatch(
      id: 'batch-1',
      productId: 'belly',
      quantity: 15,
      remainingQuantity: 12.5,
      source: 'Supplier',
      costCentavos: 23000,
      supplierId: 'farm-1',
      deliveryDate: DateTime(2026, 12, 3),
    );

    expect(product.toMap(), containsPair('pricePerKgCentavos', 28000));
    expect(product.toMap(), isNot(contains('priceCentavos')));
    expect(product.toMap(), containsPair('costCentavos', 23000));
    expect(product.toMap(), isNot(contains('remainingQuantity')));
    expect(batch.toMap(), containsPair('remainingQuantity', 12.5));
    expect(batch.toMap(), containsPair('supplierId', 'farm-1'));
    expect(
      InventoryBatch.fromMap({...batch.toMap(), 'id': batch.id}).deliveryDate,
      DateTime(2026, 12, 3),
    );
    expect(batch.toMap(), isNot(contains('priceCentavos')));
    expect(product.isArchived, isFalse);
    expect(batch.isArchived, isFalse);
  });

  test('inventory batch exposes cost per kilogram from its own cost basis', () {
    const batch = InventoryBatch(
      id: 'batch-2',
      productId: 'belly',
      quantity: 10,
      remainingQuantity: 10,
      source: 'Supplier',
      costCentavos: 20000,
      costBasisPerKgCentavos: 18500,
    );

    expect(batch.costPerKgCentavos, 18500);
  });

  test('inventory batch preserves its uploaded photo URL', () {
    final batch = InventoryBatch.fromMap({
      'id': 'batch-1',
      'productId': 'belly',
      'quantity': 15,
      'remainingQuantity': 12.5,
      'source': 'Own Slaughter',
      'costCentavos': 23000,
      'photoUrl': 'https://example.com/pig.jpg',
    });

    expect(batch.photoUrl, 'https://example.com/pig.jpg');
    expect(
      batch.toMap(),
      containsPair('photoUrl', 'https://example.com/pig.jpg'),
    );
  });

  test('missing product cost price defaults to zero', () {
    final product = Product.fromMap({
      'id': 'belly',
      'name': 'Pork Belly',
      'priceCentavos': 28000,
      'unit': 'kg',
    });

    expect(product.costCentavos, 0);
    expect(product.toMap(), containsPair('costCentavos', 0));
  });

  test('legacy piece prices are not treated as per-kilogram prices', () {
    final product = Product.fromMap({
      'id': 'head',
      'name': 'Pork Head',
      'priceCentavos': 20000,
      'unit': 'pcs',
      'avgKgPerPiece': 4,
    });

    expect(product.sellUnit, 'pc');
    expect(product.pricePerKgCentavos, 0);
    expect(product.toMap(), containsPair('sellUnit', 'pc'));
    expect(product.toMap(), containsPair('avgKgPerPiece', 4));
  });

  test('transaction item stores the per-kilogram price and sale weight', () {
    const item = TransactionItem(
      productId: 'belly',
      productName: 'Pork Belly',
      sellUnit: 'kg',
      quantity: 2,
      estimatedWeightKg: 2,
      pricePerKgCentavos: 26500,
    );

    expect(item.lineTotalCentavos, 53000);
    expect(
      item.toMap(transactionId: 'sale-1'),
      containsPair('pricePerKgCentavos', 26500),
    );
    expect(
      item.toMap(transactionId: 'sale-1'),
      isNot(contains('unitPriceCentavos')),
    );
    expect(
      item.toMap(transactionId: 'sale-1'),
      containsPair('lineTotalCentavos', 53000),
    );
  });

  test('piece FIFO uses each lot average weight and sells whole pieces', () {
    final allocations = SalesService.allocateFifoPieces(
      pieces: 3,
      lots: [
        (
          lotId: 'lot-1',
          remainingPieces: 2,
          avgKgPerPiece: 1.5,
          pricePerKgCentavos: 30000,
          costBasisPerKgCentavos: 22000,
          deliveryDate: null,
          createdAt: DateTime(2026, 12, 1),
          batchCode: null,
        ),
        (
          lotId: 'lot-2',
          remainingPieces: 2,
          avgKgPerPiece: 2,
          pricePerKgCentavos: 32000,
          costBasisPerKgCentavos: 24000,
          deliveryDate: null,
          createdAt: DateTime(2026, 12, 2),
          batchCode: null,
        ),
      ],
    );

    expect(allocations.map((item) => item.pieces), [2, 1]);
    expect(allocations.map((item) => item.estimatedWeightKg), [3, 2]);
    expect(
      allocations.fold<double>(
        0,
        (total, item) => total + item.estimatedWeightKg,
      ),
      5,
    );
  });

  test(
    'piece transaction total multiplies estimated kilograms by per-kg price',
    () {
      const item = TransactionItem(
        productId: 'head',
        productName: 'Pork Head',
        sellUnit: 'pc',
        quantity: 1,
        estimatedWeightKg: 4,
        pricePerKgCentavos: 30000,
      );

      expect(item.lineTotalCentavos, 120000);
      expect(
        item.toMap(transactionId: 'sale-2'),
        containsPair('sellUnit', 'pc'),
      );
      expect(
        item.toMap(transactionId: 'sale-2'),
        containsPair('estimatedWeightKg', 4),
      );
      expect(
        item.toMap(transactionId: 'sale-2'),
        containsPair('pricePerKgCentavos', 30000),
      );
    },
  );

  test('worked live pig batch pricing and cost allocation', () {
    const parts = [
      BatchPricePart(
        productId: 'perna',
        weightKg: 8,
        pricePerKgCentavos: 33000,
      ),
      BatchPricePart(
        productId: 'paa_hita',
        weightKg: 6,
        pricePerKgCentavos: 28000,
      ),
      BatchPricePart(productId: 'buto', weightKg: 7, pricePerKgCentavos: 25000),
      BatchPricePart(
        productId: 'bituka',
        weightKg: 3,
        pricePerKgCentavos: 15000,
      ),
      BatchPricePart(
        productId: 'maskara',
        weightKg: 7,
        pricePerKgCentavos: 12000,
      ),
    ];

    const batchCost = 500000;
    final expectedSales = PricingService.expectedSalesCentavos(parts);
    final gain = PricingService.expectedGainCentavos(
      expectedSalesCentavos: expectedSales,
      totalBatchCostCentavos: batchCost,
    );
    final allocations = PricingService.allocateLivePigCosts(
      totalBatchCostCentavos: batchCost,
      parts: parts,
    );

    expect(expectedSales, 736000);
    expect(gain, 236000);
    expect(
      PricingService.gainPercent(
        expectedSalesCentavos: expectedSales,
        expectedGainCentavos: gain,
      ),
      closeTo(32.1, 0.1),
    );
    expect(allocations, [179348, 114130, 118886, 30571, 57065]);
    expect(
      allocations.fold<int>(0, (total, value) => total + value),
      batchCost,
    );
  });

  test('live pig price estimates convert whole pieces to total weight', () {
    expect(
      PricingService.weightInKg(
        quantity: 2,
        sellUnit: 'pc',
        avgKgPerPiece: 1.75,
      ),
      3.5,
    );
    expect(
      PricingService.expectedSalesCentavos([
        BatchPricePart(
          productId: 'head',
          weightKg: PricingService.weightInKg(
            quantity: 2,
            sellUnit: 'pc',
            avgKgPerPiece: 1.75,
          ),
          pricePerKgCentavos: 30000,
        ),
      ]),
      105000,
    );
  });

  test('FIFO allocation splits quantities across lots', () {
    final lots = [
      (
        lotId: 'lot-1',
        remainingKg: 2.0,
        pricePerKgCentavos: 34000,
        costBasisPerKgCentavos: 22000,
        deliveryDate: null,
        createdAt: DateTime(2026, 12, 1),
        batchCode: null,
      ),
      (
        lotId: 'lot-2',
        remainingKg: 2.0,
        pricePerKgCentavos: 36000,
        costBasisPerKgCentavos: 23000,
        deliveryDate: null,
        createdAt: DateTime(2026, 12, 2),
        batchCode: null,
      ),
    ];

    final allocations = SalesService.allocateFifo(quantity: 3, lots: lots);

    expect(allocations.length, 2);
    expect(allocations[0].lotId, 'lot-1');
    expect(allocations[0].quantity, 2.0);
    expect(allocations[1].lotId, 'lot-2');
    expect(allocations[1].quantity, 1.0);
  });

  test(
    'stock adjustment reason and movement types have stable wire values',
    () {
      expect(StockAdjustmentReason.trimmingLoss.wireValue, 'trimming_loss');
      expect(
        StockAdjustmentReasonLabel.fromWireValue('trimming_loss'),
        StockAdjustmentReason.trimmingLoss,
      );
      expect(InventoryLogType.inStock.wireValue, 'IN');
      expect(InventoryLogType.outStock.wireValue, 'OUT');
      expect(InventoryLogType.adjustment.wireValue, 'ADJUSTMENT');
    },
  );
}
