import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/services/sales_service.dart';
import 'package:karnisiento/utils/stock_fifo.dart';

void main() {
  test('available lots use delivery day, then creation date, then ID', () {
    InventoryBatch lot(
      String id,
      int created, {
      int? delivered,
      double qty = 1,
      bool archived = false,
    }) => InventoryBatch(
      id: id,
      productId: 'p',
      quantity: 1,
      remainingQuantity: qty,
      source: 'Supplier',
      costCentavos: 0,
      createdAt: DateTime(2026, 12, created),
      deliveryDate: delivered == null ? null : DateTime(2026, 12, delivered),
      isArchived: archived,
    );
    final ordered = fifoLotsForProduct('p', [
      lot('new', 20),
      lot('b', 15, delivered: 2),
      lot('a', 16, delivered: 2),
      lot('used', 1, qty: 0),
      lot('archived', 1, archived: true),
    ]);
    expect(ordered.map((lot) => lot.id), ['b', 'a', 'new']);
    final preview = fifoPreview('p', [
      lot('new', 20, qty: 5),
      lot('old', 1, qty: 2),
    ], 3);
    expect(preview.map((entry) => (entry.lot.id, entry.quantity)), [
      ('old', 2.0),
      ('new', 1.0),
    ]);
  });

  test('same-day lots prefer earlier batch code within the same series', () {
    InventoryBatch lot(
      String id,
      String batchId,
      int hour,
      int price,
    ) => InventoryBatch(
      id: id,
      batchId: batchId,
      productId: 'p',
      quantity: 1,
      remainingQuantity: 1,
      source: 'Own Slaughter',
      costCentavos: 0,
      pricePerKgCentavos: price,
      createdAt: DateTime(2026, 12, 22, hour),
    );
    final ordered = fifoLotsForProduct('p', [
      lot('doc-002', 'LP-20261222-002', 13, 36000),
      lot('doc-001', 'LP-20261222-001', 15, 35000),
    ]);
    expect(ordered.map((lot) => lot.batchId), [
      'LP-20261222-001',
      'LP-20261222-002',
    ]);
  });

  test('same-day supplier delivery sorts by timestamp against live pig lot', () {
    final liveLot = InventoryBatch(
      id: 'doc-lp',
      batchId: 'LP-20261222-001',
      productId: 'p',
      quantity: 1,
      remainingQuantity: 1,
      source: 'Own Slaughter',
      costCentavos: 0,
      pricePerKgCentavos: 35000,
      createdAt: DateTime(2026, 12, 22, 14),
    );
    final supplierLot = InventoryBatch(
      id: 'doc-ab',
      batchId: 'AB-20261222-001',
      productId: 'p',
      quantity: 1,
      remainingQuantity: 1,
      source: 'Supplier',
      costCentavos: 0,
      pricePerKgCentavos: 40000,
      createdAt: DateTime(2026, 12, 22, 16),
      deliveryDate: DateTime(2026, 12, 22),
    );
    final ordered = fifoLotsForProduct('p', [supplierLot, liveLot]);
    expect(ordered.map((lot) => lot.batchId), [
      'LP-20261222-001',
      'AB-20261222-001',
    ]);
  });

  test(
    'kg and piece sales consume the oldest lot first even if input is shuffled',
    () {
      final old = DateTime(2026, 12, 1);
      final newer = DateTime(2026, 12, 2);
      final kg = SalesService.allocateFifo(
        quantity: 3,
        lots: [
          (
            lotId: 'new',
            remainingKg: 5.0,
            pricePerKgCentavos: 36000,
            costBasisPerKgCentavos: 0,
            deliveryDate: null,
            createdAt: newer,
            batchCode: null,
          ),
          (
            lotId: 'old',
            remainingKg: 2.0,
            pricePerKgCentavos: 35000,
            costBasisPerKgCentavos: 0,
            deliveryDate: null,
            createdAt: old,
            batchCode: null,
          ),
        ],
      );
      expect(kg.map((a) => (a.lotId, a.quantity)), [
        ('old', 2.0),
        ('new', 1.0),
      ]);
      final pieces = SalesService.allocateFifoPieces(
        pieces: 3,
        lots: [
          (
            lotId: 'new',
            remainingPieces: 4,
            avgKgPerPiece: 2.0,
            pricePerKgCentavos: 36000,
            costBasisPerKgCentavos: 0,
            deliveryDate: null,
            createdAt: newer,
            batchCode: null,
          ),
          (
            lotId: 'old',
            remainingPieces: 2,
            avgKgPerPiece: 1.0,
            pricePerKgCentavos: 35000,
            costBasisPerKgCentavos: 0,
            deliveryDate: null,
            createdAt: old,
            batchCode: null,
          ),
        ],
      );
      expect(pieces.map((a) => (a.lotId, a.pieces)), [('old', 2), ('new', 1)]);
    },
  );

  test('same-day checkout allocations prefer earlier batch code', () {
    final allocations = SalesService.allocateFifo(
      quantity: 3,
      lots: [
        (
          lotId: 'doc-002',
          remainingKg: 2.0,
          pricePerKgCentavos: 36000,
          costBasisPerKgCentavos: 0,
          deliveryDate: null,
          createdAt: DateTime(2026, 12, 22, 13),
          batchCode: 'LP-20261222-002',
        ),
        (
          lotId: 'doc-001',
          remainingKg: 2.0,
          pricePerKgCentavos: 35000,
          costBasisPerKgCentavos: 0,
          deliveryDate: null,
          createdAt: DateTime(2026, 12, 22, 15),
          batchCode: 'LP-20261222-001',
        ),
      ],
    );
    expect(allocations.map((a) => (a.lotId, a.pricePerKgCentavos)), [
      ('doc-001', 35000),
      ('doc-002', 36000),
    ]);
  });
}
