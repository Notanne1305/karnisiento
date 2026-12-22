import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/services/firestore_paths.dart';
import 'package:karnisiento/services/report_service.dart';
import 'package:karnisiento/services/shop_report_pdf.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import 'report_dashboard.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.week;
  late Future<ShopReport> _report;
  bool _exporting = false;

  Future<ShopReport> _load() =>
      ReportService(context.read<FirestorePaths>())
          .fetch(ReportRange.forPeriod(_period, DateTime.now()));

  @override
  void initState() {
    super.initState();
    _report = _load();
  }

  Future<void> _refresh() async {
    setState(() => _report = _load());
    try {
      await _report;
    } catch (_) {}
  }

  Future<void> _export(ShopReport report, {required bool print}) async {
    setState(() => _exporting = true);
    try {
      if (print) {
        await Printing.layoutPdf(
          name: 'KarniSiento report',
          onLayout: (format) => ShopReportPdf.build(report, format: format),
        );
      } else {
        final bytes = await ShopReportPdf.build(report);
        await Printing.sharePdf(
          bytes: bytes,
          filename:
              'KarniSiento-report-${DateFormat('yyyy-MM-dd').format(report.generatedAt)}.pdf',
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not create the PDF. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _changePeriod(ReportPeriod period) {
    if (_period == period) return;
    setState(() {
      _period = period;
      _report = _load();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const KarniAppBar(title: 'Reports'),
    body: SafeArea(
      child: FutureBuilder<ShopReport>(
        future: _report,
        builder: (context, snapshot) {
          final report =
              snapshot.connectionState == ConnectionState.done &&
                  !snapshot.hasError
              ? snapshot.data
              : null;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1080),
                  child: Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final period in ReportPeriod.values) ...[
                                ChoiceChip(
                                  label: Text(switch (period) {
                                    ReportPeriod.today => 'Today',
                                    ReportPeriod.week => 'Last 7 days',
                                    ReportPeriod.month => 'This month',
                                  }),
                                  selected: _period == period,
                                  onSelected: (_) => _changePeriod(period),
                                ),
                                const SizedBox(width: 8),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (report != null)
                        PopupMenuButton<String>(
                          tooltip: 'Export report',
                          enabled: !_exporting,
                          icon: const Icon(
                            Icons.ios_share_rounded,
                            color: AppColors.primary,
                          ),
                          onSelected: (value) =>
                              _export(report, print: value == 'print'),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'pdf',
                              child: Text('Save / share PDF'),
                            ),
                            PopupMenuItem(
                              value: 'print',
                              child: Text('Print report'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              if (_exporting) const LinearProgressIndicator(),
              Expanded(
                child: snapshot.connectionState != ConnectionState.done
                    ? const Center(child: CircularProgressIndicator())
                    : report == null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('Could not load the report.'),
                            TextButton(
                              onPressed: _refresh,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _refresh,
                        child: ReportDashboard(report: report, period: _period),
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
