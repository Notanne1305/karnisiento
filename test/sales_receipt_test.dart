import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/models/transaction.dart';
import 'package:karnisiento/screens/sales/receipt_screen.dart';
import 'package:karnisiento/utils/app_theme.dart';

void main() {
  testWidgets('piece receipt shows estimated weight and per-kg price', (
    tester,
  ) async {
    const receipt = SaleReceipt(
      transactionId: 'sale-1',
      items: [
        TransactionItem(
          productId: 'head',
          productName: 'Pork Head',
          sellUnit: 'pc',
          quantity: 1,
          estimatedWeightKg: 4,
          pricePerKgCentavos: 30000,
        ),
      ],
      totalCentavos: 120000,
      amountPaidCentavos: 120000,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const ReceiptScreen(receipt: receipt),
      ),
    );

    expect(find.textContaining('1 pc · ≈4.0 kg'), findsOneWidget);
    expect(find.textContaining('₱300/kg'), findsOneWidget);
    expect(find.text('₱1,200'), findsNWidgets(3));
  });
}
