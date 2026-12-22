import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/money_text.dart';

/// Sticky bottom action bar supporting either a full-width primary action
/// or a POS-style summary + checkout button.
class BottomActionBar extends StatelessWidget {
  const BottomActionBar({
    super.key,
    required this.primaryLabel,
    required this.onPrimaryPressed,
    this.primaryIcon,
    this.isLoading = false,
    this.summaryTitle,
    this.summarySubtitle,
    this.summaryCentavos,
    this.secondaryLabel,
    this.onSecondaryPressed,
  });

  final String primaryLabel;
  final VoidCallback? onPrimaryPressed;
  final IconData? primaryIcon;
  final bool isLoading;
  final String? summaryTitle;
  final String? summarySubtitle;
  final int? summaryCentavos;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryPressed;

  @override
  Widget build(BuildContext context) {
    final hasSummary =
        summaryTitle != null || summaryCentavos != null || summarySubtitle != null;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowLight,
            blurRadius: 16,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          12,
          AppSpacing.page,
          12,
        ),
        child: hasSummary
            ? Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (summaryTitle != null)
                          Text(
                            summaryTitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        if (summaryCentavos != null)
                          MoneyText(
                            summaryCentavos!,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          )
                        else if (summarySubtitle != null)
                          Text(
                            summarySubtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 140),
                      child: _buildPrimaryButton(),
                    ),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildPrimaryButton(),
                  if (secondaryLabel != null && onSecondaryPressed != null) ...[
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: isLoading ? null : onSecondaryPressed,
                      child: Text(secondaryLabel!),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildPrimaryButton() {
    final child = isLoading
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.onPrimary),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (primaryIcon != null) ...[
                Icon(primaryIcon, size: 19),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  primaryLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          );

    return SizedBox(
      height: 50,
      child: FilledButton(
        onPressed: isLoading ? null : onPrimaryPressed,
        child: child,
      ),
    );
  }
}
