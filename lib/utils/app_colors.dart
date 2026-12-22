import 'package:flutter/material.dart';

/// Centralized color palette for the KarniSiento application.
///
/// All UI colors across the app should come from [AppColors] to keep contrast
/// (>= 4.5:1 for text) and brand consistency intact.
class AppColors {
  AppColors._();

  // Brand & Surfaces
  static const Color primary = Color(0xFF6E2433);
  static const Color primaryDark = Color(0xFF521824);
  static const Color primarySoft = Color(0xFFF6E6E9);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color onPrimaryMuted = Color(0xD9FFFFFF);

  static const Color background = Color(0xFFFBEEEE);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFFDF8F8);
  static const Color border = Color(0xFFEBD0D2);
  static const Color divider = Color(0xFFF2E2E4);

  // Soft shadows instead of hard borders
  static const Color shadow = Color(0x146E2433);
  static const Color shadowLight = Color(0x0D2A1A1D);
  static const Color scrim = Color(0x522A1A1D);

  // Typography
  static const Color text = Color(0xFF2A1A1D);
  static const Color textMuted = Color(0xFF6B5557);
  static const Color neutralFill = Color(0xFFF1E4E5);
  static const Color skeletonBase = Color(0xFFEDE0E1);
  static const Color skeletonHighlight = Color(0xFFFAF3F3);
  static const Color photoPlaceholder = Color(0xFFF2C9CC);
  static const Color balanceFill = Color(0xFFF8D5D8);

  // Status Pills (>= 4.5:1 foreground on background)
  static const Color paidBg = Color(0xFFD5EEDB);
  static const Color paidFg = Color(0xFF164A25);

  static const Color partialBg = Color(0xFFFBE5B0);
  static const Color partialFg = Color(0xFF6E4100);

  static const Color debtBg = Color(0xFFFDE0E0);
  static const Color debtFg = Color(0xFFA31F2E);

  static const Color supplierBg = Color(0xFFD8E6FA);
  static const Color supplierFg = Color(0xFF1B4894);

  static const Color slaughterBg = Color(0xFFF5E1E5);
  static const Color slaughterFg = Color(0xFF6E2433);

  static const Color voidedBg = Color(0xFFEBE5E6);
  static const Color voidedFg = Color(0xFF524345);

  static const Color offlineBg = Color(0xFF3E2B2F);
  static const Color offlineFg = Color(0xFFFFFFFF);

  // Charts
  static const Color chartRevenue = primary;
  static const Color chartCash = Color(0xFF1F4E9E);
  static const Color chartReceivable = Color(0xFFC65B6B);

  // Backward-compatible aliases used by existing screens.
  static const Color textPrimary = text;
  static const Color textSecondary = textMuted;
  static const Color primaryLight = neutralFill;
  static const Color surfaceVariant = neutralFill;
  static const Color success = paidFg;
  static const Color successLight = paidBg;
  static const Color warning = partialFg;
  static const Color warningLight = partialBg;
  static const Color error = debtFg;
  static const Color errorLight = debtBg;
  static const Color info = supplierFg;
  static const Color infoLight = supplierBg;

  /// Soft elevation shadow used for modern cards across the app.
  static const List<BoxShadow> cardShadow = [
    BoxShadow(
      color: shadowLight,
      blurRadius: 16,
      offset: Offset(0, 4),
    ),
    BoxShadow(
      color: shadow,
      blurRadius: 6,
      offset: Offset(0, 1),
    ),
  ];
}
