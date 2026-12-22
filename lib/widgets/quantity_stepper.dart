import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_theme.dart';

/// Formats a decimal quantity cleanly (e.g. `2`, `2.5`, `1.25`).
String formatQuantity(double value) {
  if ((value - value.roundToDouble()).abs() < 0.001) {
    return value.round().toString();
  }
  final twoDec = value.toStringAsFixed(2);
  if (twoDec.endsWith('0')) {
    return value.toStringAsFixed(1);
  }
  return twoDec;
}

/// Compact `+/-` stepper with `0.5` default steps, 48 px tap targets,
/// light haptics, and tap-to-type numeric keypad support.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.quantity,
    required this.unit,
    required this.onChanged,
    this.step = 0.5,
    this.maxQuantity,
    this.onTapQuantity,
    this.enabled = true,
    this.allowKeypad = true,
  });

  final double quantity;
  final String unit;
  final ValueChanged<double> onChanged;
  final double step;
  final double? maxQuantity;
  final VoidCallback? onTapQuantity;
  final bool enabled;
  final bool allowKeypad;

  void _stepBy(double delta) {
    final nextRaw = ((quantity + delta) * 100).round() / 100;
    var next = nextRaw < 0 ? 0.0 : nextRaw;
    if (maxQuantity != null && next > maxQuantity!) {
      next = maxQuantity!;
    }
    if ((next - quantity).abs() < 0.0001) return;
    HapticFeedback.lightImpact();
    onChanged(next);
  }

  Future<void> _openKeypad(BuildContext context) async {
    if (onTapQuantity != null) {
      onTapQuantity!();
      return;
    }
    if (!allowKeypad) return;
    final entered = await NumericKeypadSheet.show(
      context,
      title: 'Enter Quantity ($unit)',
      initialValue: quantity > 0 ? formatQuantity(quantity) : '',
      unitLabel: unit,
      maxValue: maxQuantity,
    );
    if (entered != null) {
      HapticFeedback.lightImpact();
      onChanged(entered);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canDecrement = enabled && quantity > 0;
    final canIncrement =
        enabled && (maxQuantity == null || quantity < maxQuantity!);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepperButton(
            icon: Icons.remove_rounded,
            tooltip: 'Decrease quantity by ${formatQuantity(step)} $unit',
            enabled: canDecrement,
            onPressed: () => _stepBy(-step),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 56, minHeight: 48),
            child: InkWell(
              onTap: enabled ? () => _openKeypad(context) : null,
              borderRadius: BorderRadius.circular(8),
              child: Semantics(
                button: true,
                label: 'Quantity ${formatQuantity(quantity)} $unit. Tap to type.',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        formatQuantity(quantity),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        unit,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          _StepperButton(
            icon: Icons.add_rounded,
            tooltip: 'Increase quantity by ${formatQuantity(step)} $unit',
            enabled: canIncrement,
            onPressed: () => _stepBy(step),
          ),
        ],
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: IconButton(
        tooltip: tooltip,
        onPressed: enabled ? onPressed : null,
        padding: EdgeInsets.zero,
        icon: Icon(
          icon,
          size: 20,
          color: enabled ? AppColors.primary : AppColors.textMuted.withValues(alpha: 0.4),
        ),
      ),
    );
  }
}

/// Fast, thumb-friendly numeric keypad bottom sheet for typing exact weights
/// or currency values.
class NumericKeypadSheet extends StatefulWidget {
  const NumericKeypadSheet({
    super.key,
    required this.title,
    this.initialValue = '',
    this.unitLabel = '',
    this.prefix = '',
    this.maxValue,
    this.allowDecimal = true,
  });

  final String title;
  final String initialValue;
  final String unitLabel;
  final String prefix;
  final double? maxValue;
  final bool allowDecimal;

  static Future<double?> show(
    BuildContext context, {
    required String title,
    String initialValue = '',
    String unitLabel = '',
    String prefix = '',
    double? maxValue,
    bool allowDecimal = true,
  }) {
    return showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      builder: (_) => NumericKeypadSheet(
        title: title,
        initialValue: initialValue,
        unitLabel: unitLabel,
        prefix: prefix,
        maxValue: maxValue,
        allowDecimal: allowDecimal,
      ),
    );
  }

  @override
  State<NumericKeypadSheet> createState() => _NumericKeypadSheetState();
}

class _NumericKeypadSheetState extends State<NumericKeypadSheet> {
  late String _input;

  @override
  void initState() {
    super.initState();
    _input = widget.initialValue;
  }

  double? get _parsed => _input.isEmpty ? 0 : double.tryParse(_input);

  String? get _validationError {
    if (_input.isEmpty) return null;
    final val = double.tryParse(_input);
    if (val == null || !val.isFinite || val < 0) {
      return 'Enter a valid number.';
    }
    if (widget.maxValue != null && val > widget.maxValue!) {
      return 'Maximum available is ${formatQuantity(widget.maxValue!)} ${widget.unitLabel}.';
    }
    return null;
  }

  void _tapKey(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      if (key == 'backspace') {
        if (_input.isNotEmpty) {
          _input = _input.substring(0, _input.length - 1);
        }
        return;
      }
      if (key == '.') {
        if (!widget.allowDecimal || _input.contains('.')) return;
        _input = _input.isEmpty ? '0.' : '$_input.';
        return;
      }
      if (_input == '0') {
        _input = key;
        return;
      }
      if (_input.contains('.')) {
        final decimals = _input.split('.').last;
        if (decimals.length >= 2) return;
      }
      if (_input.length >= 8) return;
      _input += key;
    });
  }

  @override
  Widget build(BuildContext context) {
    final error = _validationError;
    final parsed = _parsed;
    final canConfirm = parsed != null && error == null;

    return SafeArea(
      child: Padding(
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
            Text(
              widget.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${widget.prefix}${_input.isEmpty ? '0' : _input}',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (widget.unitLabel.isNotEmpty)
                    Text(
                      widget.unitLabel,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                ],
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 6),
              Text(
                error,
                style: const TextStyle(
                  color: AppColors.debtFg,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.1,
              children: [
                for (final digit in ['1', '2', '3', '4', '5', '6', '7', '8', '9'])
                  _KeypadButton(label: digit, onTap: () => _tapKey(digit)),
                _KeypadButton(
                  label: widget.allowDecimal ? '.' : '00',
                  onTap: () => _tapKey(widget.allowDecimal ? '.' : '00'),
                ),
                _KeypadButton(label: '0', onTap: () => _tapKey('0')),
                _KeypadButton(
                  icon: Icons.backspace_outlined,
                  semanticLabel: 'Backspace',
                  onTap: () => _tapKey('backspace'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _input = ''),
                    child: const Text('Clear'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: canConfirm ? () => Navigator.pop(context, parsed) : null,
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({
    this.label,
    this.icon,
    this.semanticLabel,
    required this.onTap,
  });

  final String? label;
  final IconData? icon;
  final String? semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel ?? label,
      child: Material(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          child: Center(
            child: icon != null
                ? Icon(icon, size: 22, color: AppColors.text)
                : Text(
                    label!,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
