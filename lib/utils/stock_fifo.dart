import 'package:karnisiento/models/inventory_batch.dart';

DateTime fifoReceivedAt({DateTime? deliveryDate, DateTime? createdAt}) =>
    deliveryDate ?? createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);

DateTime fifoReceivedDay({DateTime? deliveryDate, DateTime? createdAt}) {
  final date = fifoReceivedAt(deliveryDate: deliveryDate, createdAt: createdAt);
  return DateTime(date.year, date.month, date.day);
}

String fifoLotCode({
  String? batchId,
  String? referenceId,
  required String fallbackId,
}) {
  for (final value in [batchId, referenceId]) {
    final trimmed = value?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
  }
  return fallbackId;
}

String _batchPrefix(String code) {
  final separator = code.indexOf('-');
  return separator <= 0 ? '' : code.substring(0, separator);
}

int compareFifoLots({
  required DateTime? aDeliveryDate,
  required DateTime? aCreatedAt,
  required String aCode,
  required String aId,
  required DateTime? bDeliveryDate,
  required DateTime? bCreatedAt,
  required String bCode,
  required String bId,
}) {
  // FIFO follows the actual stock-in timestamp. Delivery dates can be entered
  // later or refer to an earlier supplier date, so they must not override when
  // the batch was recorded in inventory.
  final epoch = DateTime.fromMillisecondsSinceEpoch(0);
  final aStockedAt = aCreatedAt ?? aDeliveryDate ?? epoch;
  final bStockedAt = bCreatedAt ?? bDeliveryDate ?? epoch;
  final stockedOrder = aStockedAt.compareTo(bStockedAt);
  if (stockedOrder != 0) return stockedOrder;

  final aPrefix = _batchPrefix(aCode);
  if (aPrefix.isNotEmpty && aPrefix == _batchPrefix(bCode)) {
    final codeOrder = aCode.compareTo(bCode);
    if (codeOrder != 0) return codeOrder;
  }

  final codeOrder = aCode.compareTo(bCode);
  if (codeOrder != 0) return codeOrder;
  return aId.compareTo(bId);
}

DateTime inventoryLotReceivedAt(InventoryBatch lot) =>
    fifoReceivedAt(deliveryDate: lot.deliveryDate, createdAt: lot.createdAt);

int compareInventoryLots(InventoryBatch a, InventoryBatch b) => compareFifoLots(
  aDeliveryDate: a.deliveryDate,
  aCreatedAt: a.createdAt,
  aCode: fifoLotCode(
    batchId: a.batchId,
    referenceId: a.referenceId,
    fallbackId: a.id,
  ),
  aId: a.id,
  bDeliveryDate: b.deliveryDate,
  bCreatedAt: b.createdAt,
  bCode: fifoLotCode(
    batchId: b.batchId,
    referenceId: b.referenceId,
    fallbackId: b.id,
  ),
  bId: b.id,
);

List<InventoryBatch> fifoLotsForProduct(
  String productId,
  Iterable<InventoryBatch> lots,
) =>
    lots
        .where(
          (lot) =>
              lot.productId == productId &&
              !lot.isArchived &&
              lot.remainingQuantity > 0,
        )
        .toList()
      ..sort(compareInventoryLots);

List<({InventoryBatch lot, double quantity})> fifoPreview(
  String productId,
  Iterable<InventoryBatch> lots,
  double quantity, {
  bool pieces = false,
}) {
  if (!quantity.isFinite || quantity <= 0) return const [];
  var remaining = quantity;
  final result = <({InventoryBatch lot, double quantity})>[];
  for (final lot in fifoLotsForProduct(productId, lots)) {
    if (remaining <= 0) break;
    final available = pieces
        ? lot.remainingQuantity.floorToDouble()
        : lot.remainingQuantity;
    final taken = available < remaining ? available : remaining;
    if (taken <= 0) continue;
    result.add((lot: lot, quantity: taken));
    remaining -= taken;
  }
  return result;
}
