import 'package:flutter/material.dart';
import 'package:karnisiento/models/stock_adjustment.dart';

Future<({double quantity, StockAdjustmentReason reason})?>
showStockAdjustmentDialog(BuildContext context, String unit) async {
  var quantityText = '';
  final formKey = GlobalKey<FormState>();
  var reason = StockAdjustmentReason.spoilage;
  var isIncrease = false;
  final result =
      await showDialog<({double quantity, StockAdjustmentReason reason})>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Adjust Stock'),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Decrease')),
                        ButtonSegment(value: true, label: Text('Increase')),
                      ],
                      selected: {isIncrease},
                      onSelectionChanged: (value) => setDialogState(() {
                        isIncrease = value.first;
                        if (isIncrease) {
                          reason = StockAdjustmentReason.countCorrection;
                        }
                      }),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      onChanged: (value) => quantityText = value,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Quantity ($unit)',
                      ),
                      validator: (text) {
                        final quantity = double.tryParse(text?.trim() ?? '');
                        return quantity == null ||
                                !quantity.isFinite ||
                                quantity <= 0
                            ? 'Enter a quantity greater than zero.'
                            : null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<StockAdjustmentReason>(
                      key: ValueKey(reason),
                      initialValue: reason,
                      decoration: const InputDecoration(labelText: 'Reason'),
                      items: StockAdjustmentReason.values
                          .map(
                            (item) => DropdownMenuItem(
                              value: item,
                              child: Text(item.label),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            reason = value;
                            if (reason !=
                                StockAdjustmentReason.countCorrection) {
                              isIncrease = false;
                            }
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (!formKey.currentState!.validate()) return;
                  final value = double.tryParse(quantityText.trim());
                  if (value == null) return;
                  Navigator.pop(dialogContext, (
                    quantity: isIncrease ? value : -value,
                    reason: reason,
                  ));
                },
                child: const Text('Save Adjustment'),
              ),
            ],
          ),
        ),
      );
  return result;
}
