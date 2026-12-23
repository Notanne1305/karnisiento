import 'package:cloud_firestore/cloud_firestore.dart';

class InventoryBatch {
  const InventoryBatch({
    required this.id,
    required this.productId,
    required this.quantity,
    required this.remainingQuantity,
    required this.source,
    required this.costCentavos,
    this.unit = 'kg',
    this.supplierId,
    this.deliveryDate,
    this.referenceId,
    this.batchId,
    this.isArchived = false,
    this.createdAt,
    this.updatedAt,
    this.updatedByUserId,
    this.photoUrl,
    this.photoPublicId,
    this.pricePerKgCentavos,
    this.costBasisPerKgCentavos,
    this.avgKgPerPiece,
    this.pieceWeightsKg = const [],
    this.remainingPieceWeightsKg = const [],
    this.priceHistory = const [],
  });

  final String id;
  final String productId;
  final double quantity;
  final double remainingQuantity;
  final String source;
  final int costCentavos;
  final String unit;
  final String? supplierId;
  final DateTime? deliveryDate;
  final String? referenceId;
  final String? batchId;
  final bool isArchived;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? updatedByUserId;
  final String? photoUrl;
  final String? photoPublicId;
  final int? pricePerKgCentavos;
  final int? costBasisPerKgCentavos;
  final double? avgKgPerPiece;
  final List<double> pieceWeightsKg;
  final List<double> remainingPieceWeightsKg;

  final List<Map<String, dynamic>> priceHistory;

  int? get costPerKgCentavos {
    final costBasis = costBasisPerKgCentavos;
    if (costBasis != null) return costBasis;

    final unitCost = costCentavos.toDouble();
    if (source.trim().toLowerCase() == 'own slaughter') {
      final weightKg = unit == 'kg'
          ? quantity
          : quantity * (avgKgPerPiece ?? 0);
      return weightKg > 0 ? (unitCost / weightKg).round() : null;
    }
    if (unit == 'kg') return costCentavos;

    final averageWeight = avgKgPerPiece;
    return averageWeight != null && averageWeight > 0
        ? (unitCost / averageWeight).round()
        : null;
  }

  factory InventoryBatch.fromMap(Map<String, dynamic> map) => InventoryBatch(
    id: map['id'] as String,
    productId: map['productId'] as String? ?? '',
    quantity: (map['quantity'] as num?)?.toDouble() ?? 0,
    remainingQuantity:
        (map['remainingQuantity'] as num?)?.toDouble() ??
        (map['quantity'] as num?)?.toDouble() ??
        0,
    source: map['source'] as String? ?? '',
    costCentavos: (map['costCentavos'] as num?)?.toInt() ?? 0,
    unit: map['unit'] as String? ?? 'kg',
    supplierId: map['supplierId'] as String?,
    deliveryDate: _asDateTime(map['deliveryDate']),
    referenceId: map['referenceId'] as String?,
    batchId: map['batchId'] as String? ?? map['referenceId'] as String?,
    isArchived: map['isArchived'] as bool? ?? false,
    createdAt: _asDateTime(map['createdAt']),
    updatedAt: _asDateTime(map['updatedAt']),
    updatedByUserId: map['updatedByUserId'] as String?,
    photoUrl: _photoUrl(map),
    photoPublicId: map['photoPublicId'] as String?,
    pricePerKgCentavos: (map['pricePerKgCentavos'] as num?)?.toInt(),
    costBasisPerKgCentavos: (map['costBasisPerKgCentavos'] as num?)?.toInt(),
    avgKgPerPiece: (map['avgKgPerPiece'] as num?)?.toDouble(),
    pieceWeightsKg: _weights(map['pieceWeightsKg']),
    remainingPieceWeightsKg: _weights(map['remainingPieceWeightsKg']),
    priceHistory: map['priceHistory'] is List
        ? (map['priceHistory'] as List)
              .whereType<Map>()
              .map((entry) => Map<String, dynamic>.from(entry))
              .toList()
        : const [],
  );

  Map<String, dynamic> toMap() => {
    'productId': productId,
    'quantity': quantity,
    'remainingQuantity': remainingQuantity,
    'source': source,
    'costCentavos': costCentavos,
    'unit': unit,
    if (supplierId != null) 'supplierId': supplierId,
    if (deliveryDate != null) 'deliveryDate': Timestamp.fromDate(deliveryDate!),
    if (referenceId != null) 'referenceId': referenceId,
    if (batchId != null) 'batchId': batchId,
    'isArchived': isArchived,
    if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
    if (updatedAt != null) 'updatedAt': Timestamp.fromDate(updatedAt!),
    if (updatedByUserId != null) 'updatedByUserId': updatedByUserId,
    if (photoUrl != null) 'photoUrl': photoUrl,
    if (photoPublicId != null) 'photoPublicId': photoPublicId,
    if (pricePerKgCentavos != null) 'pricePerKgCentavos': pricePerKgCentavos,
    if (costBasisPerKgCentavos != null)
      'costBasisPerKgCentavos': costBasisPerKgCentavos,
    if (avgKgPerPiece != null) 'avgKgPerPiece': avgKgPerPiece,
    if (pieceWeightsKg.isNotEmpty) 'pieceWeightsKg': pieceWeightsKg,
    if (remainingPieceWeightsKg.isNotEmpty)
      'remainingPieceWeightsKg': remainingPieceWeightsKg,
    if (priceHistory.isNotEmpty) 'priceHistory': priceHistory,
  };

  static DateTime? _asDateTime(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  static String? _photoUrl(Map<String, dynamic> map) {
    for (final value in [map['photoUrl'], map['documentationUrl']]) {
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  static List<double> _weights(Object? value) => value is List
      ? value.whereType<num>().map((item) => item.toDouble()).toList()
      : const [];
}
