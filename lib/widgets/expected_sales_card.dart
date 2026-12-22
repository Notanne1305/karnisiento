import 'package:flutter/material.dart';
import 'package:karnisiento/services/pricing_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';

class ExpectedSalesCard extends StatelessWidget {
  const ExpectedSalesCard({
    super.key,
    required this.expectedSalesCentavos,
    required this.totalBatchCostCentavos,
    required this.expectedGainCentavos,
  });

  final int expectedSalesCentavos;
  final int totalBatchCostCentavos;
  final int expectedGainCentavos;

  @override
  Widget build(BuildContext context) {
    final gainPercent = PricingService.gainPercent(
      expectedSalesCentavos: expectedSalesCentavos,
      expectedGainCentavos: expectedGainCentavos,
    );
    final progress = totalBatchCostCentavos <= 0
        ? 0.0
        : (expectedSalesCentavos / totalBatchCostCentavos).clamp(0.0, 1.0);
    final negative = expectedGainCentavos < 0;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Expected Sales'),
              Text(formatPeso(expectedSalesCentavos)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Batch Cost'),
              Text(formatPeso(totalBatchCostCentavos)),
            ],
          ),
          const Divider(),
          Text(
            'EXPECTED GAIN',
            style: TextStyle(
              color: negative ? AppColors.debtFg : AppColors.success,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            '${formatPeso(expectedGainCentavos)} · ${gainPercent.toStringAsFixed(1)}%',
            style: TextStyle(
              color: negative ? AppColors.debtFg : AppColors.success,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(value: progress),
          if (negative) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.warningLight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'At these prices this batch loses ${formatPeso(-expectedGainCentavos)}',
                style: const TextStyle(
                  color: AppColors.warning,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
