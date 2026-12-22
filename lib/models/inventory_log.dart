import 'package:cloud_firestore/cloud_firestore.dart';

enum InventoryLogType { inStock, outStock, adjustment }

extension InventoryLogTypeValue on InventoryLogType {
  String get wireValue => switch (this) {
    InventoryLogType.inStock => 'IN',
    InventoryLogType.outStock => 'OUT',
    InventoryLogType.adjustment => 'ADJUSTMENT',
  };

  static InventoryLogType fromWireValue(String value) => switch (value) {
    'IN' => InventoryLogType.inStock,
    'OUT' => InventoryLogType.outStock,
    'ADJUSTMENT' => InventoryLogType.adjustment,
    _ => throw FormatException('Unknown inventory log type: $value'),
  };
}

class InventoryLog {
  const InventoryLog({
    required this.id,
    required this.batchId,
    required this.productId,
    required this.type,
    required this.quantity,
    required this.reason,
    required this.timestamp,
    required this.userId,
    this.referenceId,
  });

  final String id;
  final String batchId;
  final String productId;
  final InventoryLogType type;
  final double quantity;
  final String reason;
  final String? referenceId;
  final DateTime timestamp;
  final String userId;

  factory InventoryLog.fromMap(Map<String, dynamic> map) => InventoryLog(
    id: map['id'] as String,
    batchId: map['batchId'] as String? ?? '',
    productId: map['productId'] as String? ?? '',
    type: InventoryLogTypeValue.fromWireValue(map['type'] as String),
    quantity: (map['quantity'] as num).toDouble(),
    reason: map['reason'] as String,
    referenceId: map['referenceId'] as String?,
    timestamp: map['timestamp'] is Timestamp
        ? (map['timestamp'] as Timestamp).toDate()
        : map['timestamp'] is DateTime
        ? map['timestamp'] as DateTime
        : DateTime.now(),
    userId: map['userId'] as String,
  );

  Map<String, dynamic> toMap() => {
    'batchId': batchId,
    'productId': productId,
    'type': type.wireValue,
    'quantity': quantity,
    'reason': reason,
    if (referenceId != null) 'referenceId': referenceId,
    'timestamp': Timestamp.fromDate(timestamp),
    'userId': userId,
  };
}
