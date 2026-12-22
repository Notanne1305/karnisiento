import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/models/transaction.dart';
import 'package:karnisiento/utils/stock_fifo.dart';

int fifoCurrentPrice(Product product, Iterable<InventoryBatch> lots) {
  final next = fifoLotsForProduct(product.id, lots).firstOrNull;
  if ((next?.pricePerKgCentavos ?? 0) > 0) return next!.pricePerKgCentavos!;
  if (product.pricePerKgCentavos > 0) return product.pricePerKgCentavos;
  if ((product.lastPricePerKgCentavos ?? 0) > 0) {
    return product.lastPricePerKgCentavos!;
  }
  return 0;
}

List<TransactionItem> fifoSaleItems({
  required Product product,
  required List<InventoryBatch> lots,
  required double quantity,
  required int fallbackPricePerKg,
}) {
  if (!quantity.isFinite ||
      quantity <= 0 ||
      (product.isPieceBased && quantity % 1 != 0)) {
    throw FormatException('Enter a valid quantity for ${product.name}.');
  }
  final preview = fifoPreview(
    product.id,
    lots,
    quantity,
    pieces: product.isPieceBased,
  );
  final result = <TransactionItem>[];
  var allocated = 0.0;
  for (final entry in preview) {
    final lot = entry.lot;
    final average = lot.avgKgPerPiece ?? product.avgKgPerPiece;
    if (product.isPieceBased &&
        (average == null || !average.isFinite || average <= 0)) {
      throw StateError(
        'Set an average weight for every piece lot before selling.',
      );
    }
    final storedPrice = lot.pricePerKgCentavos;
    final price = storedPrice != null && storedPrice > 0
        ? storedPrice
        : fallbackPricePerKg;
    if (price <= 0) {
      throw StateError(
        'Set a selling price for batch ${lot.batchId ?? lot.id}.',
      );
    }
    result.add(
      TransactionItem(
        productId: product.id,
        productName: product.name,
        sellUnit: product.sellUnit,
        quantity: entry.quantity,
        estimatedWeightKg: product.isPieceBased
            ? entry.quantity * average!
            : entry.quantity,
        pricePerKgCentavos: price,
        lotId: lot.id,
        costBasisPerKgCentavos: lot.costBasisPerKgCentavos,
      ),
    );
    allocated += entry.quantity;
  }
  if (quantity - allocated > 1e-9) {
    throw StateError('Not enough ${product.name} in stock.');
  }
  return result;
}
