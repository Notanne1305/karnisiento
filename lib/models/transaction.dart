class TransactionItem {
  const TransactionItem({
    required this.productId,
    required this.productName,
    required this.sellUnit,
    required this.quantity,
    required this.estimatedWeightKg,
    required this.pricePerKgCentavos,
    this.lotId,
    this.costBasisPerKgCentavos,
    this.pieceIndexes = const [],
    this.pieceWeightsKg = const [],
  });

  final String productId;
  final String productName;
  final String sellUnit;
  final double quantity;
  final double estimatedWeightKg;
  final int pricePerKgCentavos;
  final String? lotId;
  final int? costBasisPerKgCentavos;
  final List<int> pieceIndexes;
  final List<double> pieceWeightsKg;

  factory TransactionItem.fromMap(Map<String, dynamic> data) => TransactionItem(
    productId: data['productId'] as String? ?? '',
    productName: data['productName'] as String? ?? 'Product',
    sellUnit: data['sellUnit'] as String? ?? 'kg',
    quantity: (data['quantity'] as num?)?.toDouble() ?? 0,
    estimatedWeightKg:
        (data['estimatedWeightKg'] as num?)?.toDouble() ??
        (data['quantity'] as num?)?.toDouble() ??
        0,
    pricePerKgCentavos: (data['pricePerKgCentavos'] as num?)?.toInt() ?? 0,
    lotId: data['lotId'] as String?,
    costBasisPerKgCentavos: (data['costBasisPerKgCentavos'] as num?)?.toInt(),
    pieceIndexes: data['pieceIndexes'] is List
        ? (data['pieceIndexes'] as List).whereType<num>().map((value) => value.toInt()).toList()
        : const [],
    pieceWeightsKg: data['pieceWeightsKg'] is List
        ? (data['pieceWeightsKg'] as List).whereType<num>().map((value) => value.toDouble()).toList()
        : const [],
  );

  int get lineTotalCentavos => (estimatedWeightKg * pricePerKgCentavos).round();

  TransactionItem withEstimatedWeight(double weightKg) => TransactionItem(
    productId: productId,
    productName: productName,
    sellUnit: sellUnit,
    quantity: quantity,
    estimatedWeightKg: weightKg,
    pricePerKgCentavos: pricePerKgCentavos,
    lotId: lotId,
    costBasisPerKgCentavos: costBasisPerKgCentavos,
    pieceIndexes: pieceIndexes,
    pieceWeightsKg: pieceWeightsKg,
  );

  Map<String, dynamic> toMap({required String transactionId}) => {
    'transactionId': transactionId,
    'productId': productId,
    'productName': productName,
    'sellUnit': sellUnit,
    'quantity': quantity,
    'estimatedWeightKg': estimatedWeightKg,
    'pricePerKgCentavos': pricePerKgCentavos,
    'lineTotalCentavos': lineTotalCentavos,
    if (lotId != null) 'lotId': lotId,
    if (costBasisPerKgCentavos != null)
      'costBasisPerKgCentavos': costBasisPerKgCentavos,
    if (pieceIndexes.isNotEmpty) 'pieceIndexes': pieceIndexes,
    if (pieceWeightsKg.isNotEmpty) 'pieceWeightsKg': pieceWeightsKg,
  };
}

class SaleReceipt {
  const SaleReceipt({
    required this.transactionId,
    required this.items,
    required this.totalCentavos,
    required this.amountPaidCentavos,
    this.customerName,
    this.paymentMethod,
    this.date,
    this.paymentDueDate,
    this.cashReceivedCentavos,
    this.paymentReference,
    this.paymentPhotoUrl,
  });

  final String transactionId;
  final List<TransactionItem> items;
  final int totalCentavos;
  final int amountPaidCentavos;
  final String? customerName;
  final String? paymentMethod;
  final DateTime? date;
  final DateTime? paymentDueDate;
  final int? cashReceivedCentavos;
  final String? paymentReference;
  final String? paymentPhotoUrl;

  int get balanceCentavos => totalCentavos - amountPaidCentavos;
}
