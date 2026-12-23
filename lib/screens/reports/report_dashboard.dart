import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/services/report_service.dart';
import 'package:karnisiento/services/shop_report_pdf.dart';
import 'package:karnisiento/utils/app_colors.dart';

String _reportUnitLabel(String unit) => switch (unit.trim().toLowerCase()) {
  'kg' || 'kilogram' || 'kilograms' => 'per kilogram',
  'pc' || 'pcs' || 'piece' || 'pieces' => 'per piece',
  _ => unit,
};

class SalesBucket {
  const SalesBucket(this.label, this.description, this.centavos);
  final String label;
  final String description;
  final int centavos;
}

/// Calendar-based buckets keep the chart and the selected report in sync.
List<SalesBucket> reportSalesBuckets(ShopReport report, ReportPeriod period) {
  final start = report.range.start;
  if (period == ReportPeriod.today) {
    return [
      for (var hour = 0; hour < 24; hour += 4)
        SalesBucket(
          DateFormat('ha')
              .format(DateTime(start.year, start.month, start.day, hour)),
          '${DateFormat('ha').format(DateTime(start.year, start.month, start.day, hour))} – ${DateFormat('ha').format(DateTime(start.year, start.month, start.day, hour + 4))}',
          report.sales
              .where(
                (sale) => sale.date.hour >= hour && sale.date.hour < hour + 4,
              )
              .fold<int>(0, (total, sale) => total + sale.total),
        ),
    ];
  }
  final days = <DateTime>[];
  for (
    var day = DateTime(start.year, start.month, start.day);
    day.isBefore(report.range.end);
    day = DateTime(day.year, day.month, day.day + 1)
  ) {
    days.add(day);
  }
  final totals = <DateTime, int>{};
  for (final sale in report.sales) {
    final day = DateTime(sale.date.year, sale.date.month, sale.date.day);
    totals[day] = (totals[day] ?? 0) + sale.total;
  }
  return [
    for (final day in days)
      SalesBucket(
        period == ReportPeriod.week
            ? DateFormat('EEE').format(day)
            : '${day.day}',
        DateFormat('MMM d, yyyy').format(day),
        totals[day] ?? 0,
      ),
  ];
}

typedef ReportExportCallback = void Function(
  ShopReportKind kind, {
  required bool print,
});

class ReportDashboard extends StatelessWidget {
  const ReportDashboard({
    super.key,
    required this.report,
    required this.period,
    this.onExport,
  });
  final ShopReport report;
  final ReportPeriod period;
  final ReportExportCallback? onExport;

  @override
  Widget build(BuildContext context) {
    final stockByUnit = <String, List<ReportStock>>{};
    for (final item in report.stock) {
      stockByUnit.putIfAbsent(item.unit, () => []).add(item);
    }
    final average = report.sales.isEmpty
        ? 0
        : (report.revenue / report.sales.length).round();
    final metrics = [
      _MetricData(
        'Sales revenue',
        ShopReportPdf.money(report.revenue),
        Icons.trending_up_rounded,
        AppColors.chartRevenue,
      ),
      _MetricData(
        'Collections',
        ShopReportPdf.money(report.collections),
        Icons.payments_outlined,
        AppColors.chartCash,
      ),
      _MetricData(
        'Transactions',
        '${report.sales.length}',
        Icons.receipt_long_outlined,
        AppColors.primary,
      ),
      _MetricData(
        'Average sale',
        ShopReportPdf.money(average),
        Icons.shopping_bag_outlined,
        AppColors.chartCash,
      ),
    ];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              'Report overview',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            Text(
              ShopReportPdf.periodLabel(report.range),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textMuted),
            ),
            if (report.fromCache)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Some data is from the local cache.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 760 ? 4 : 2;
                final width =
                    (constraints.maxWidth - (columns - 1) * 10) / columns;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final metric in metrics)
                      SizedBox(
                        width: width,
                        child: _MetricCard(data: metric),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            _Panel(
              title: 'Sales report',
              kind: ShopReportKind.sales,
              onExport: onExport,
              subtitle: period == ReportPeriod.today
                  ? 'Revenue by 4-hour period'
                  : 'Daily revenue',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SalesChart(report: report, period: period),
                  const SizedBox(height: 12),
                  Text(
                    'Recent sales',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final sale in report.sales.take(5))
                    _DetailRow(
                      title: sale.customer,
                      subtitle: DateFormat('MMM d, h:mm a').format(sale.date),
                      value: ShopReportPdf.money(sale.total),
                    ),
                  if (report.sales.length > 5)
                    _DetailsButton(
                      label: 'View all sales',
                      rows: [
                        for (final sale in report.sales)
                          (
                            '${sale.customer} · ${DateFormat('MMM d, h:mm a').format(sale.date)}',
                            ShopReportPdf.money(sale.total),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final inventory = _Panel(
                  title: 'Inventory levels',
                  kind: ShopReportKind.inventory,
                  onExport: onExport,
                  subtitle: 'Current stock · highest quantities by unit',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (stockByUnit.isEmpty)
                        const _NoData('No inventory records.'),
                      for (final entry in stockByUnit.entries) ...[
                        if (stockByUnit.length > 1)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              _reportUnitLabel(entry.key),
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                          ),
                        _RankedBars(
                          values: [
                            for (final item
                                in (List<ReportStock>.of(entry.value)..sort(
                                      (a, b) =>
                                          b.quantity.compareTo(a.quantity),
                                    ))
                                    .take(5))
                              _BarValue(
                                item.name,
                                item.quantity,
                                '${_quantity(item.quantity)} ${_reportUnitLabel(item.unit)}',
                              ),
                          ],
                          color: AppColors.chartCash,
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (report.stock.isNotEmpty)
                        _DetailsButton(
                          label: 'View all inventory',
                          rows: [
                            for (final item in report.stock)
                              (
                                item.name,
                                '${_quantity(item.quantity)} ${_reportUnitLabel(item.unit)}',
                              ),
                          ],
                        ),
                    ],
                  ),
                );
                final debts = _Panel(
                  title: 'Outstanding balances',
                  kind: ShopReportKind.balances,
                  onExport: onExport,
                  subtitle: 'Current customer balances',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ShopReportPdf.money(report.outstanding),
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(color: AppColors.chartReceivable),
                      ),
                      const SizedBox(height: 14),
                      _RankedBars(
                        values: [
                          for (final debt
                              in (List<ReportDebt>.of(report.debts)..sort(
                                    (a, b) => b.balance.compareTo(a.balance),
                                  ))
                                  .take(5))
                            _BarValue(
                              debt.name,
                              debt.balance.toDouble(),
                              ShopReportPdf.money(debt.balance),
                            ),
                        ],
                        color: AppColors.chartReceivable,
                      ),
                      if (report.debts.isNotEmpty)
                        _DetailsButton(
                          label: 'View all balances',
                          rows: [
                            for (final debt in report.debts)
                              (debt.name, ShopReportPdf.money(debt.balance)),
                          ],
                        ),
                    ],
                  ),
                );
                if (constraints.maxWidth >= 760) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: inventory),
                      const SizedBox(width: 12),
                      Expanded(child: debts),
                    ],
                  );
                }
                return Column(
                  children: [inventory, const SizedBox(height: 12), debts],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

String _quantity(double value) =>
    NumberFormat('#,##0.##', 'en_US').format(value);

class _MetricData {
  const _MetricData(this.label, this.value, this.icon, this.color);
  final String label;
  final String value;
  final IconData icon;
  final Color color;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.data});
  final _MetricData data;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: data.color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(data.icon, color: data.color, size: 20),
        ),
        const SizedBox(height: 10),
        Text(data.label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 3),
        Text(
          data.value,
          style: Theme.of(context).textTheme.titleLarge,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.subtitle,
    required this.child,
    required this.kind,
    required this.onExport,
  });
  final String title;
  final String subtitle;
  final Widget child;
  final ShopReportKind kind;
  final ReportExportCallback? onExport;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            if (onExport != null)
              PopupMenuButton<bool>(
                tooltip: 'Print or save ${kind.title}',
                icon: const Icon(
                  Icons.print_outlined,
                  color: AppColors.primary,
                ),
                onSelected: (print) => onExport!(kind, print: print),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: true, child: Text('Print')),
                  PopupMenuItem(value: false, child: Text('Save / share PDF')),
                ],
              ),
          ],
        ),
        const SizedBox(height: 3),
        Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        child,
      ],
    ),
  );
}

class _SalesChart extends StatefulWidget {
  const _SalesChart({required this.report, required this.period});
  final ShopReport report;
  final ReportPeriod period;

  @override
  State<_SalesChart> createState() => _SalesChartState();
}

class _SalesChartState extends State<_SalesChart> {
  int? _selected;

  @override
  void didUpdateWidget(covariant _SalesChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report != widget.report ||
        oldWidget.period != widget.period) {
      _selected = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final buckets = reportSalesBuckets(widget.report, widget.period);
    final maxValue = buckets.fold<double>(
      0,
      (max, bucket) => math.max(max, bucket.centavos / 100),
    );
    final ceiling = maxValue <= 0 ? 1.0 : maxValue * 1.15;
    final selected = _selected == null ? null : buckets[_selected!];
    final compact = NumberFormat.compact(locale: 'en_US');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (selected != null) ...[
          Text(
            '${selected.description} · ${ShopReportPdf.money(selected.centavos)}',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
        ],
        Semantics(
          label: 'Sales revenue chart. Select a bar for its value.',
          child: SizedBox(
            height: 220,
            child: BarChart(
              BarChartData(
                minY: 0,
                maxY: ceiling,
                alignment: BarChartAlignment.spaceAround,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: ceiling / 4,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: AppColors.divider, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      interval: ceiling / 4,
                      getTitlesWidget: (value, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(
                          compact.format(value),
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        final step = buckets.length > 15 ? 5 : 1;
                        if (index < 0 ||
                            index >= buckets.length ||
                            index % step != 0) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 8,
                          child: Text(
                            buckets[index].label,
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.textMuted,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (_, _, _, _) => null,
                  ),
                  touchCallback: (event, response) {
                    if (event is FlTapUpEvent && response?.spot != null) {
                      setState(
                        () => _selected = response!.spot!.touchedBarGroupIndex,
                      );
                    }
                  },
                ),
                barGroups: [
                  for (var i = 0; i < buckets.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: buckets[i].centavos / 100,
                          width: buckets.length > 15 ? 7 : 18,
                          color: _selected == i
                              ? AppColors.primaryDark
                              : AppColors.chartRevenue,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        if (maxValue == 0)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: _NoData('No sales in this period.'),
          ),
      ],
    );
  }
}

class _BarValue {
  const _BarValue(this.name, this.value, this.display);
  final String name;
  final double value;
  final String display;
}

class _RankedBars extends StatelessWidget {
  const _RankedBars({required this.values, required this.color});
  final List<_BarValue> values;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final maxValue = values.fold<double>(
      0,
      (max, item) => math.max(max, item.value),
    );
    if (values.isEmpty) return const _NoData('No records found.');
    return Column(
      children: [
        for (final item in values)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        item.display,
                        textAlign: TextAlign.end,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: maxValue == 0
                        ? 0
                        : (item.value / maxValue).clamp(0.0, 1.0),
                    minHeight: 8,
                    backgroundColor: AppColors.neutralFill,
                    valueColor: AlwaysStoppedAnimation(color),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _NoData extends StatelessWidget {
  const _NoData(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(message, style: Theme.of(context).textTheme.bodySmall),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.title,
    required this.subtitle,
    required this.value,
  });
  final String title;
  final String subtitle;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      ],
    ),
  );
}

class _DetailsButton extends StatelessWidget {
  const _DetailsButton({required this.label, required this.rows});
  final String label;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(label, style: Theme.of(context).textTheme.titleLarge),
            ),
            const Divider(),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: rows.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (_, index) => _DetailRow(
                  title: rows[index].$1,
                  subtitle: '',
                  value: rows[index].$2,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    child: Text(label),
  );
}
