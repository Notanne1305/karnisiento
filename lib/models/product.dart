import 'package:cloud_firestore/cloud_firestore.dart';

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.pricePerKgCentavos,
    this.costCentavos = 0,
    this.lastPricePerKgCentavos,
    this.sellUnit = 'kg',
    this.avgKgPerPiece,
    double? lowStockKg,
    this.isArchived = false,
    this.updatedAt,
    this.updatedByUserId,
    this.createdAt,
    this.photoUrl,
    this.photoPublicId,
  }) : lowStockKg =
           lowStockKg ?? (sellUnit == 'pc' || sellUnit == 'pcs' ? 2.0 : 5.0);

  final String id;
  final String name;
  final int pricePerKgCentavos;
  final int costCentavos;
  final int? lastPricePerKgCentavos;
  final String sellUnit;
  final double? avgKgPerPiece;
  final double lowStockKg;
  final bool isArchived;
  final DateTime? updatedAt;
  final String? updatedByUserId;
  final DateTime? createdAt;
  final String? photoUrl;
  final String? photoPublicId;

  bool get isPieceBased => sellUnit == 'pc' || sellUnit == 'pcs';

  factory Product.fromMap(Map<String, dynamic> map) {
    final sellUnit = _normalizeSellUnit(
      map['sellUnit'] as String? ?? map['unit'] as String? ?? 'kg',
    );
    final legacyPrice = (map['priceCentavos'] as num?)?.toInt();
    return Product(
      id: map['id'] as String,
      name: map['name'] as String? ?? '',
      pricePerKgCentavos:
          (map['pricePerKgCentavos'] as num?)?.toInt() ??
          (sellUnit == 'kg' ? legacyPrice : null) ??
          0,
      costCentavos: (map['costCentavos'] as num?)?.toInt() ?? 0,
      lastPricePerKgCentavos:
          (map['lastPricePerKgCentavos'] as num?)?.toInt() ??
          (sellUnit == 'kg'
              ? (map['lastPriceCentavos'] as num?)?.toInt()
              : null),
      sellUnit: sellUnit,
      avgKgPerPiece: (map['avgKgPerPiece'] as num?)?.toDouble(),
      lowStockKg:
          (map['lowStockKg'] as num?)?.toDouble() ??
          (sellUnit == 'pc' ? 2.0 : 5.0),
      isArchived: map['isArchived'] as bool? ?? false,
      updatedAt: _asDateTime(map['updatedAt']),
      updatedByUserId: map['updatedByUserId'] as String?,
      createdAt: _asDateTime(map['createdAt']),
      photoUrl: map['photoUrl'] as String?,
      photoPublicId: map['photoPublicId'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'pricePerKgCentavos': pricePerKgCentavos,
    'costCentavos': costCentavos,
    if (lastPricePerKgCentavos != null)
      'lastPricePerKgCentavos': lastPricePerKgCentavos,
    'sellUnit': sellUnit == 'pcs' ? 'pc' : sellUnit,
    if (avgKgPerPiece != null) 'avgKgPerPiece': avgKgPerPiece,
    'lowStockKg': lowStockKg,
    'isArchived': isArchived,
    if (updatedAt != null) 'updatedAt': Timestamp.fromDate(updatedAt!),
    if (updatedByUserId != null) 'updatedByUserId': updatedByUserId,
    if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
    if (photoUrl != null && photoUrl!.isNotEmpty) 'photoUrl': photoUrl,
    if (photoPublicId != null && photoPublicId!.isNotEmpty)
      'photoPublicId': photoPublicId,
  };

  static DateTime? _asDateTime(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  static String _normalizeSellUnit(String value) =>
      value == 'pcs' ? 'pc' : value;
}
