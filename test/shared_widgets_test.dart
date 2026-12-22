import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';

void main() {
  Widget wrap(Widget child, {double textScale = 1.0}) {
    return MaterialApp(
      theme: buildAppTheme(),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(body: child),
      ),
    );
  }

  testWidgets('QuantityStepper increments/decrements by 0.5 kg', (
    tester,
  ) async {
    double qty = 1.0;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => wrap(
          Center(
            child: QuantityStepper(
              quantity: qty,
              unit: 'kg',
              onChanged: (next) => setState(() => qty = next),
            ),
          ),
        ),
      ),
    );

    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pump();
    expect(find.text('1.5'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.remove_rounded));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
  });

  test('DecimalTextInputFormatter accepts at most two decimal places', () {
    final formatter = DecimalTextInputFormatter();
    const empty = TextEditingValue();
    final valid = formatter.formatEditUpdate(
      empty,
      const TextEditingValue(text: '12.34'),
    );
    final invalid = formatter.formatEditUpdate(
      valid,
      const TextEditingValue(text: '12.345'),
    );

    expect(valid.text, '12.34');
    expect(invalid.text, '12.34');
  });

  testWidgets(
    'PaymentSheet switches modes and shows due-date chips only when balance remains',
    (tester) async {
      PaymentSheetResult? result;
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () async {
                  result = await PaymentSheet.show(
                    context,
                    totalCentavos: 82000,
                    customerName: 'Juan Dela Cruz',
                  );
                },
                child: const Text('Pay'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pay'));
      await tester.pumpAndSettle();

      // Full mode: no due-date chips
      expect(find.text('Change due'), findsOneWidget);
      expect(find.text('+7 days'), findsNothing);

      // Quick amount ₱1,000 yields ₱180 change
      await tester.tap(find.text('₱1,000'));
      await tester.pumpAndSettle();
      expect(find.text('₱180'), findsOneWidget);

      // Partial mode shows due-date chips
      await tester.tap(find.text('Partial'));
      await tester.pumpAndSettle();
      expect(find.text('Remaining balance'), findsOneWidget);
      expect(find.text('+3 days'), findsOneWidget);
      expect(find.text('+7 days'), findsOneWidget);
      expect(find.text('+15 days'), findsOneWidget);

      await tester.tap(find.text('Confirm Credit Sale'));
      await tester.pumpAndSettle();
      expect(result, isNotNull);
      expect(result!.remainingCentavos, greaterThan(0));
      expect(result!.paymentDueDate, isNotNull);
    },
  );

  testWidgets('Shared cards and pills survive 1.3x text scale cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              SummaryCard(
                label: 'Today Sales',
                centavos: 1280050,
                icon: Icons.payments_outlined,
              ),
              SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  StatusPill('Paid', status: StatusKind.paid),
                  StatusPill('Partial', status: StatusKind.partial),
                  StatusPill('Overdue', status: StatusKind.overdue),
                  StatusPill('Low stock', status: StatusKind.lowStock),
                  StatusPill('Own Slaughter', status: StatusKind.ownSlaughter),
                  StatusPill('Supplier', status: StatusKind.supplier),
                ],
              ),
              SizedBox(height: 12),
              EmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'No items yet',
                subtitle: 'Add pork cuts to begin selling.',
              ),
            ],
          ),
        ),
        textScale: 1.3,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
