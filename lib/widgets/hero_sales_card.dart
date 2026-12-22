import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/metric_chip.dart';
import 'package:karnisiento/widgets/money_text.dart';

/// Maroon hero card summarizing today's sales, 7-day trend, cash collected, and receivables.
class HeroSalesCard extends StatelessWidget {
  const HeroSalesCard({
    super.key,
    required this.todaySalesCentavos,
    required this.salesDeltaPercent,
    required this.last7DaysSalesCentavos,
    required this.cashCollectedTodayCentavos,
    required this.receivablesCentavos,
    required this.onTap,
  });

  final int todaySalesCentavos;
  final double? salesDeltaPercent;
  final List<int> last7DaysSalesCentavos;
  final int cashCollectedTodayCentavos;
  final int receivablesCentavos;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final spots = _buildSpots(last7DaysSalesCentavos);
    final maxY = spots.fold<double>(
      0,
      (prev, spot) => math.max(prev, spot.y),
    );

    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.page),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      "Today's sales",
                      style: TextStyle(
                        color: AppColors.onPrimaryMuted,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'See full reports',
                        style: TextStyle(
                          color: AppColors.onPrimaryMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: AppColors.onPrimaryMuted,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  MoneyText(
                    todaySalesCentavos,
                    style: const TextStyle(
                      color: AppColors.onPrimary,
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                  if (salesDeltaPercent != null)
                    _DeltaChip(deltaPercent: salesDeltaPercent!),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 54,
                child: LineChart(
                  LineChartData(
                    minY: 0,
                    maxY: maxY <= 0 ? 1 : maxY * 1.15,
                    gridData: const FlGridData(show: false),
                    titlesData: const FlTitlesData(show: false),
                    borderData: FlBorderData(show: false),
                    lineTouchData: const LineTouchData(enabled: false),
                    lineBarsData: [
                      LineChartBarData(
                        spots: spots,
                        isCurved: true,
                        preventCurveOverShooting: true,
                        color: AppColors.onPrimary,
                        barWidth: 2.5,
                        isStrokeCapRound: true,
                        dotData: const FlDotData(show: false),
                        belowBarData: BarAreaData(
                          show: true,
                          color: AppColors.onPrimary.withValues(alpha: 0.15),
                        ),
                      ),
                    ],
                  ),
                  duration: AppSpacing.normal,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: MetricChip(
                      label: 'Cash collected',
                      centavos: cashCollectedTodayCentavos,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MetricChip(
                      label: 'Receivables',
                      centavos: receivablesCentavos,
                      subtitle: 'all unpaid balances',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<FlSpot> _buildSpots(List<int> values) {
    if (values.isEmpty) {
      return const [FlSpot(0, 0), FlSpot(1, 0)];
    }
    return [
      for (var i = 0; i < values.length; i++)
        FlSpot(i.toDouble(), values[i] / 100.0),
    ];
  }
}

class _DeltaChip extends StatelessWidget {
  const _DeltaChip({required this.deltaPercent});

  final double deltaPercent;

  @override
  Widget build(BuildContext context) {
    final isUp = deltaPercent > 0;
    final isDown = deltaPercent < 0;
    final absPct = deltaPercent.abs();
    final formatted = absPct.toStringAsFixed(absPct % 1 == 0 ? 0 : 1);
    final label = isUp
        ? 'Up $formatted% vs yesterday'
        : isDown
        ? 'Down $formatted% vs yesterday'
        : '0% vs yesterday';
    final icon = isUp
        ? Icons.trending_up_rounded
        : isDown
        ? Icons.trending_down_rounded
        : Icons.trending_flat_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.onPrimary.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.onPrimary),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.onPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
