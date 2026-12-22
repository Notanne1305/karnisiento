import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_theme.dart';

/// Formats integer centavos into Philippine Peso currency text (e.g. `₱1,250` or `₱1,250.50`).
String formatPeso(int centavos, {bool forceDecimals = false}) {
  final showDecimals = forceDecimals || centavos % 100 != 0;
  final formatter = NumberFormat.currency(
    locale: 'en_PH',
    symbol: '₱',
    decimalDigits: showDecimals ? 2 : 0,
  );
  return formatter.format(centavos / 100);
}

/// Displays an integer-centavo monetary amount with optional subtle animated
/// number transitions and tabular numerals.
class MoneyText extends StatelessWidget {
  const MoneyText(
    this.centavos, {
    super.key,
    this.style,
    this.animate = true,
    this.forceDecimals = false,
    this.prefix = '',
    this.suffix = '',
    this.textAlign,
    this.maxLines = 1,
  });

  final int centavos;
  final TextStyle? style;
  final bool animate;
  final bool forceDecimals;
  final String prefix;
  final String suffix;
  final TextAlign? textAlign;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final effectiveStyle =
        (style ??
                const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ))
            .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

    if (!animate) {
      return Text(
        '$prefix${formatPeso(centavos, forceDecimals: forceDecimals)}$suffix',
        style: effectiveStyle,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: centavos.toDouble()),
      duration: AppSpacing.fast,
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        final rounded = value.round();
        return Text(
          '$prefix${formatPeso(rounded, forceDecimals: forceDecimals)}$suffix',
          style: effectiveStyle,
          textAlign: textAlign,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }
}
