class BatchPricePart {
  const BatchPricePart({
    required this.productId,
    required this.weightKg,
    required this.pricePerKgCentavos,
  });

  final String productId;
  final double weightKg;
  final int pricePerKgCentavos;
}

class PricingService {
  const PricingService();

  static double weightInKg({
    required double quantity,
    required String sellUnit,
    double? avgKgPerPiece,
  }) {
    if (!quantity.isFinite || quantity < 0) {
      throw ArgumentError('Quantity must be a finite non-negative value.');
    }
    if (sellUnit == 'kg') return quantity;
    if (sellUnit != 'pc' && sellUnit != 'pcs') {
      throw ArgumentError.value(sellUnit, 'sellUnit');
    }
    if (quantity % 1 != 0 ||
        avgKgPerPiece == null ||
        !avgKgPerPiece.isFinite ||
        avgKgPerPiece <= 0) {
      throw ArgumentError(
        'Piece quantities must be whole numbers and have a valid average weight.',
      );
    }
    return quantity * avgKgPerPiece;
  }

  static int expectedSalesCentavos(List<BatchPricePart> parts) => parts.fold(
    0,
    (total, part) =>
        total + ((part.weightKg * part.pricePerKgCentavos).round()),
  );

  static int expectedGainCentavos({
    required int expectedSalesCentavos,
    required int totalBatchCostCentavos,
  }) => expectedSalesCentavos - totalBatchCostCentavos;

  static double gainPercent({
    required int expectedSalesCentavos,
    required int expectedGainCentavos,
  }) => expectedSalesCentavos == 0
      ? 0
      : expectedGainCentavos / expectedSalesCentavos * 100;

  static List<int> allocateLivePigCosts({
    required int totalBatchCostCentavos,
    required List<BatchPricePart> parts,
  }) {
    if (parts.isEmpty) return const [];
    final salesValues = parts
        .map((part) => part.weightKg * part.pricePerKgCentavos)
        .toList();
    final salesTotal = salesValues.fold<double>(
      0,
      (total, value) => total + value,
    );
    if (salesTotal <= 0) {
      return List<int>.filled(parts.length, 0);
    }

    var largestIndex = 0;
    var largestValue = salesValues.first;
    for (var index = 0; index < parts.length; index++) {
      if (salesValues[index] > largestValue) {
        largestValue = salesValues[index];
        largestIndex = index;
      }
    }
    final allocations = List<int>.filled(parts.length, 0);
    var allocated = 0;
    for (var index = 0; index < parts.length; index++) {
      if (index == largestIndex) continue;
      final allocation = salesValues[index] <= 0
          ? 0
          : ((totalBatchCostCentavos * salesValues[index]) / salesTotal)
                .round();
      allocations[index] = allocation;
      allocated += allocation;
    }
    allocations[largestIndex] = totalBatchCostCentavos - allocated;
    return allocations;
  }
}
