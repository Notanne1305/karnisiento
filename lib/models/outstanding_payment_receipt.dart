class OutstandingPaymentReceipt {
  const OutstandingPaymentReceipt({
    required this.id,
    required this.transactionId,
    required this.customerName,
    required this.amountCentavos,
    required this.remainingCentavos,
    required this.method,
    required this.date,
    this.cashReceivedCentavos,
    this.reference,
    this.photoUrl,
  });

  final String id;
  final String transactionId;
  final String customerName;
  final int amountCentavos;
  final int? remainingCentavos;
  final String method;
  final DateTime date;
  final int? cashReceivedCentavos;
  final String? reference;
  final String? photoUrl;

  int get changeCentavos =>
      (cashReceivedCentavos ?? amountCentavos) - amountCentavos;
}
