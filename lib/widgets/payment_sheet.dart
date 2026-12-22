import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/money_text.dart';

/// Checkout payment mode inside [PaymentSheet].
enum PaymentMode { full, partial, payLater }

/// Result returned when the user confirms payment inside [PaymentSheet].
class PaymentSheetResult {
  const PaymentSheetResult({
    required this.mode,
    required this.tenderedCentavos,
    required this.amountPaidCentavos,
    required this.changeCentavos,
    required this.remainingCentavos,
    this.paymentDueDate,
  });

  final PaymentMode mode;
  final int tenderedCentavos;
  final int amountPaidCentavos;
  final int changeCentavos;
  final int remainingCentavos;
  final DateTime? paymentDueDate;
}

/// Fast POS payment bottom sheet with hero total, quick-amount chips,
/// auto-calculated change/balance, payment mode toggle, and conditional due-date chips.
class PaymentSheet extends StatefulWidget {
  const PaymentSheet({
    super.key,
    required this.totalCentavos,
    this.customerName = 'Walk-in',
    this.initialMode = PaymentMode.full,
  });

  final int totalCentavos;
  final String customerName;
  final PaymentMode initialMode;

  static Future<PaymentSheetResult?> show(
    BuildContext context, {
    required int totalCentavos,
    String customerName = 'Walk-in',
    PaymentMode initialMode = PaymentMode.full,
  }) {
    return showModalBottomSheet<PaymentSheetResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PaymentSheet(
        totalCentavos: totalCentavos,
        customerName: customerName,
        initialMode: initialMode,
      ),
    );
  }

  @override
  State<PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<PaymentSheet> {
  late PaymentMode _mode;
  late final TextEditingController _amountController;
  DateTime _dueDate = DateUtils.dateOnly(
    DateTime.now().add(const Duration(days: 7)),
  );
  int? _selectedDaysOffset = 7;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    final initialText = _mode == PaymentMode.full
        ? _formatInputCentavos(widget.totalCentavos)
        : '';
    _amountController = TextEditingController(text: initialText);
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  String _formatInputCentavos(int centavos) {
    final value = centavos / 100;
    return centavos % 100 == 0
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(2);
  }

  int? get _parsedTenderedCentavos {
    if (_mode == PaymentMode.payLater) return 0;
    final raw = _amountController.text.trim().replaceAll(',', '');
    if (raw.isEmpty) return null;
    final parsed = double.tryParse(raw);
    if (parsed == null || !parsed.isFinite || parsed < 0) return null;
    return (parsed * 100).round();
  }

  int get _effectiveTendered => _parsedTenderedCentavos ?? 0;

  int get _amountPaidCentavos {
    if (_mode == PaymentMode.payLater) return 0;
    return _effectiveTendered.clamp(0, widget.totalCentavos);
  }

  int get _changeCentavos {
    if (_mode != PaymentMode.full) return 0;
    return (_effectiveTendered - widget.totalCentavos).clamp(0, 1 << 30);
  }

  int get _remainingCentavos {
    return (widget.totalCentavos - _amountPaidCentavos).clamp(
      0,
      widget.totalCentavos,
    );
  }

  String? get _validationError {
    if (_mode == PaymentMode.payLater) return null;
    final tendered = _parsedTenderedCentavos;
    if (tendered == null) {
      return 'Enter the amount received.';
    }
    if (_mode == PaymentMode.full && tendered < widget.totalCentavos) {
      return 'Full payment requires at least ${formatPeso(widget.totalCentavos)}.';
    }
    if (_mode == PaymentMode.partial) {
      if (tendered <= 0) {
        return 'Partial payment must be greater than ₱0 (or pick Pay later).';
      }
      if (tendered >= widget.totalCentavos) {
        return 'Amount covers the full total. Switch to Pay in full.';
      }
    }
    return null;
  }

  void _setMode(PaymentMode mode) {
    HapticFeedback.selectionClick();
    setState(() {
      _mode = mode;
      if (mode == PaymentMode.full) {
        _amountController.text = _formatInputCentavos(widget.totalCentavos);
      } else if (mode == PaymentMode.payLater) {
        _amountController.text = '0';
      } else {
        final half = (widget.totalCentavos / 2).round();
        _amountController.text = _formatInputCentavos(half);
      }
    });
  }

  void _applyQuickAmount(int centavos) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_mode == PaymentMode.payLater) {
        _mode = centavos >= widget.totalCentavos
            ? PaymentMode.full
            : PaymentMode.partial;
      } else if (_mode == PaymentMode.partial &&
          centavos >= widget.totalCentavos) {
        _mode = PaymentMode.full;
      }
      _amountController.text = _formatInputCentavos(centavos);
    });
  }

  void _selectDueOffset(int days) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedDaysOffset = days;
      _dueDate = DateUtils.dateOnly(DateTime.now().add(Duration(days: days)));
    });
  }

  Future<void> _pickCustomDueDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate.isBefore(today) ? today : _dueDate,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() {
        _dueDate = DateUtils.dateOnly(picked);
        _selectedDaysOffset = null;
      });
    }
  }

  void _confirm() {
    if (_validationError != null) return;
    HapticFeedback.lightImpact();
    Navigator.pop(
      context,
      PaymentSheetResult(
        mode: _mode,
        tenderedCentavos: _effectiveTendered,
        amountPaidCentavos: _amountPaidCentavos,
        changeCentavos: _changeCentavos,
        remainingCentavos: _remainingCentavos,
        paymentDueDate: _remainingCentavos > 0 ? _dueDate : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final error = _validationError;
    final hasBalance = _remainingCentavos > 0;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            0,
            AppSpacing.page,
            AppSpacing.page,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Payment',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Customer: ${widget.customerName}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  MoneyText(
                    widget.totalCentavos,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SegmentedButton<PaymentMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: PaymentMode.full,
                    label: Text('Pay in full'),
                  ),
                  ButtonSegment(
                    value: PaymentMode.partial,
                    label: Text('Partial'),
                  ),
                  ButtonSegment(
                    value: PaymentMode.payLater,
                    label: Text('Pay later'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (selection) => _setMode(selection.first),
              ),
              const SizedBox(height: 14),
              if (_mode != PaymentMode.payLater) ...[
                TextField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                  decoration: InputDecoration(
                    labelText: _mode == PaymentMode.full
                        ? 'Cash received'
                        : 'Partial amount paid',
                    prefixText: '₱ ',
                    errorText: error,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _QuickAmountChip(
                      label: 'Exact',
                      selected: _effectiveTendered == widget.totalCentavos,
                      onTap: () => _applyQuickAmount(widget.totalCentavos),
                    ),
                    for (final preset in const [50000, 100000, 200000])
                      _QuickAmountChip(
                        label: formatPeso(preset),
                        selected: _effectiveTendered == preset,
                        onTap: () => _applyQuickAmount(preset),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              AnimatedContainer(
                duration: AppSpacing.fast,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: hasBalance ? AppColors.partialBg : AppColors.paidBg,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      hasBalance ? 'Remaining balance' : 'Change due',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: hasBalance ? AppColors.partialFg : AppColors.paidFg,
                      ),
                    ),
                    MoneyText(
                      hasBalance ? _remainingCentavos : _changeCentavos,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: hasBalance ? AppColors.partialFg : AppColors.paidFg,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasBalance) ...[
                const SizedBox(height: 14),
                Text(
                  'Payment due date',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final days in const [3, 7, 15])
                      ChoiceChip(
                        label: Text('+$days days'),
                        selected: _selectedDaysOffset == days,
                        selectedColor: AppColors.primary,
                        labelStyle: TextStyle(
                          color: _selectedDaysOffset == days
                              ? AppColors.onPrimary
                              : AppColors.text,
                          fontWeight: FontWeight.w700,
                        ),
                        onSelected: (_) => _selectDueOffset(days),
                      ),
                    ChoiceChip(
                      label: Text(
                        _selectedDaysOffset == null
                            ? DateFormat('MMM d').format(_dueDate)
                            : 'Custom',
                      ),
                      selected: _selectedDaysOffset == null,
                      selectedColor: AppColors.primary,
                      labelStyle: TextStyle(
                        color: _selectedDaysOffset == null
                            ? AppColors.onPrimary
                            : AppColors.text,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) => _pickCustomDueDate(),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Due on ${DateFormat('EEEE, MMM d, yyyy').format(_dueDate)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: error == null ? _confirm : null,
                  child: Text(
                    hasBalance ? 'Confirm Credit Sale' : 'Complete Sale',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAmountChip extends StatelessWidget {
  const _QuickAmountChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.primary,
      labelStyle: TextStyle(
        color: selected ? AppColors.onPrimary : AppColors.text,
        fontWeight: FontWeight.w700,
      ),
      onSelected: (_) => onTap(),
    );
  }
}
