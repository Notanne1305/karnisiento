import 'package:cloud_firestore/cloud_firestore.dart';

class LivePigRegistration {
  const LivePigRegistration({
    required this.id,
    required this.batchCode,
    required this.purchaseDate,
    required this.liveWeightKg,
    required this.purchaseCostCentavos,
    required this.supplierId,
    required this.status,
    this.documentationUrl,
    this.createdAt,
    this.currentStep = 1,
    this.photoPublicId,
    this.draftFields = const {},
  });

  final String id;
  final String batchCode;
  final DateTime purchaseDate;
  final double liveWeightKg;
  final int purchaseCostCentavos;
  final String supplierId;
  final String status;
  final String? documentationUrl;
  final DateTime? createdAt;
  final int currentStep;
  final String? photoPublicId;
  final Map<String, String> draftFields;

  factory LivePigRegistration.fromMap(Map<String, dynamic> map) =>
      LivePigRegistration(
        id: map['id'] as String,
        batchCode: map['batchCode'] as String? ?? map['id'] as String,
        purchaseDate: _asDateTime(map['purchaseDate']) ?? DateTime.now(),
        liveWeightKg: (map['liveWeightKg'] as num?)?.toDouble() ?? 0,
        purchaseCostCentavos:
            (map['purchaseCostCentavos'] as num?)?.toInt() ?? 0,
        supplierId: map['supplierId'] as String? ?? '',
        status: map['status'] as String? ?? 'pending',
        documentationUrl:
            map['photoUrl'] as String? ?? map['documentationUrl'] as String?,
        createdAt: _asDateTime(map['createdAt']),
        currentStep: (map['currentStep'] as num?)?.toInt() ?? 1,
        photoPublicId: map['photoPublicId'] as String?,
        draftFields: {
          if (map['draftFields'] is Map)
            for (final entry in (map['draftFields'] as Map).entries)
              if (entry.key is String && entry.value is String)
                entry.key as String: entry.value as String,
        },
      );

  Map<String, dynamic> toMap() => {
    'registrationType': 'live_pig',
    'batchCode': batchCode,
    'purchaseDate': Timestamp.fromDate(purchaseDate),
    'liveWeightKg': liveWeightKg,
    'purchaseCostCentavos': purchaseCostCentavos,
    'supplierId': supplierId,
    'status': status,
    'currentStep': currentStep,
    'documentationUrl': documentationUrl,
    'photoUrl': documentationUrl,
    'photoPublicId': photoPublicId,
    'draftFields': draftFields,
    if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
  };

  static DateTime? _asDateTime(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}
