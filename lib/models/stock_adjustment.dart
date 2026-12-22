import 'package:cloud_firestore/cloud_firestore.dart';

enum StockAdjustmentReason {
  spoilage,
  trimmingLoss,
  weightShrinkage,
  damaged,
  ownUse,
  countCorrection,
}

extension StockAdjustmentReasonLabel on StockAdjustmentReason {
  String get label => switch (this) {
    StockAdjustmentReason.spoilage => 'Spoilage',
    StockAdjustmentReason.trimmingLoss => 'Trimming loss',
    StockAdjustmentReason.weightShrinkage => 'Weight shrinkage',
    StockAdjustmentReason.damaged => 'Damaged',
    StockAdjustmentReason.ownUse => 'Own use',
    StockAdjustmentReason.countCorrection => 'Count correction',
  };

  String get wireValue => switch (this) {
    StockAdjustmentReason.spoilage => 'spoilage',
    StockAdjustmentReason.trimmingLoss => 'trimming_loss',
    StockAdjustmentReason.weightShrinkage => 'weight_shrinkage',
    StockAdjustmentReason.damaged => 'damaged',
    StockAdjustmentReason.ownUse => 'own_use',
    StockAdjustmentReason.countCorrection => 'count_correction',
  };

  static StockAdjustmentReason fromWireValue(String value) =>
      StockAdjustmentReason.values.firstWhere(
        (reason) => reason.wireValue == value,
      );
}

class StockAdjustment {
  const StockAdjustment({
    required this.id,
    required this.batchId,
    required this.quantityChanged,
    required this.reason,
    required this.date,
    required this.adjustedByUserId,
  });

  final String id;
  final String batchId;

  /// Negative values remove stock; positive values are count corrections.
  final double quantityChanged;
  final StockAdjustmentReason reason;
  final DateTime date;
  final String adjustedByUserId;

  factory StockAdjustment.fromMap(Map<String, dynamic> map) => StockAdjustment(
    id: map['id'] as String,
    batchId: map['batchId'] as String,
    quantityChanged: (map['quantityChanged'] as num).toDouble(),
    reason: StockAdjustmentReasonLabel.fromWireValue(map['reason'] as String),
    date: (map['date'] as Timestamp).toDate(),
    adjustedByUserId: map['adjustedByUserId'] as String,
  );

  Map<String, dynamic> toMap() => {
    'batchId': batchId,
    'quantityChanged': quantityChanged,
    'reason': reason.wireValue,
    'date': Timestamp.fromDate(date),
    'adjustedByUserId': adjustedByUserId,
  };
}
