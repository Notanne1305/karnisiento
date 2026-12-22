import 'package:cloud_firestore/cloud_firestore.dart';

class SalesLogEntry {
  const SalesLogEntry({
    required this.id,
    required this.data,
    required this.isDebtPayment,
  });
  final String id;
  final Map<String, dynamic> data;
  final bool isDebtPayment;

  DateTime? get date => data['date'] is Timestamp
      ? (data['date'] as Timestamp).toDate()
      : data['date'] is DateTime
      ? data['date'] as DateTime
      : null;
}
