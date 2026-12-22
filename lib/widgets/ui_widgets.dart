import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_theme.dart';

export 'add_fab.dart';
export 'attention_row.dart';
export 'bottom_action_bar.dart';
export 'empty_state.dart';
export 'hero_sales_card.dart';
export 'metric_chip.dart';
export 'money_text.dart';
export 'payment_sheet.dart';
export 'product_list_tile.dart';
export 'quantity_stepper.dart';
export 'quick_action_button.dart';
export 'section_header.dart';
export 'status_pill.dart';
export 'stock_level_card.dart';
export 'stock_source_card.dart';
export 'summary_card.dart';

/// Soft-elevated rounded surface card used across KarniSiento.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.padding = 14,
    this.radius = AppSpacing.radiusMd,
    this.color = AppColors.surface,
    this.onTap,
  });

  final Widget child;
  final double padding;
  final double radius;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: EdgeInsets.all(padding), child: child);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: AppColors.cardShadow,
      ),
      child: onTap == null
          ? content
          : Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(radius),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(radius),
                child: content,
              ),
            ),
    );
  }
}

class DangerZone extends StatelessWidget {
  const DangerZone({
    super.key,
    required this.description,
    required this.children,
  });

  final String description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Color.lerp(AppColors.surface, AppColors.debtBg, 0.3),
      border: Border.all(color: AppColors.debtFg),
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: AppColors.debtFg),
            const SizedBox(width: 8),
            Text(
              'Danger zone',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.debtFg,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(description, style: const TextStyle(color: AppColors.textMuted)),
        if (children.isNotEmpty) const SizedBox(height: 12),
        ...children,
      ],
    ),
  );
}

/// Labeled form text field styled cleanly for light Material 3 surfaces.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.keyboardType,
    this.readOnly = false,
    this.onTap,
    this.onChanged,
    this.prefixText,
    this.suffixText,
    this.errorText,
    this.maxLines = 1,
    this.textInputAction,
    this.inputFormatters,
    this.focusNode,
    this.enabled = true,
    this.autofocus = false,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final TextInputType? keyboardType;
  final bool readOnly;
  final VoidCallback? onTap;
  final ValueChanged<String>? onChanged;
  final String? prefixText;
  final String? suffixText;
  final String? errorText;
  final int maxLines;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final FocusNode? focusNode;
  final bool enabled;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          focusNode: focusNode,
          enabled: enabled,
          autofocus: autofocus,
          onSubmitted: onSubmitted,
          readOnly: readOnly,
          onTap: onTap,
          onChanged: onChanged,
          keyboardType: keyboardType,
          maxLines: maxLines,
          textInputAction: textInputAction,
          inputFormatters: inputFormatters,
          decoration: InputDecoration(
            hintText: hint,
            prefixText: prefixText,
            suffixText: suffixText,
            errorText: errorText,
          ),
        ),
      ],
    );
  }
}

class AppDropdownField<T> extends StatelessWidget {
  const AppDropdownField({
    super.key,
    required this.label,
    required this.items,
    required this.onChanged,
    this.value,
    this.hint,
    this.errorText,
  });

  final String label;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final T? value;
  final String? hint;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 6),
        DropdownButtonFormField<T>(
          initialValue: value,
          decoration: InputDecoration(hintText: hint, errorText: errorText),
          items: items,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class DecimalTextInputFormatter extends TextInputFormatter {
  DecimalTextInputFormatter({this.decimalRange = 2});

  final int decimalRange;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final pattern = RegExp('^\\d*(?:\\.\\d{0,$decimalRange})?\$');
    return pattern.hasMatch(newValue.text) ? newValue : oldValue;
  }
}
