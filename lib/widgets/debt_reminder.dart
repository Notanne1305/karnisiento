import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/services/sales_service.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

final appNavigatorKey = GlobalKey<NavigatorState>();

class DebtReminder extends StatefulWidget {
  const DebtReminder({super.key, required this.child});
  final Widget child;

  @override
  State<DebtReminder> createState() => _DebtReminderState();
}

class _DebtReminderState extends State<DebtReminder>
    with WidgetsBindingObserver {
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  Timer? _timer;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _sales = [];
  final _shown = <String>{};
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscription = context.read<SalesService>().watchTransactions().listen((
      snapshot,
    ) {
      _sales = snapshot.docs;
      _check();
    }, onError: (Object _) {});
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  void _check() {
    if (!mounted ||
        _showing ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
      return;
    }
    final context = appNavigatorKey.currentContext;
    if (context == null) return;
    final due = _sales.where((doc) {
      final data = doc.data();
      final date = data['paymentDueDate'];
      return (data['balanceCentavos'] as num? ?? 0) > 0 &&
          date is Timestamp &&
          !DateUtils.dateOnly(date.toDate())
              .isAfter(DateUtils.dateOnly(DateTime.now())) &&
          !_shown.contains(doc.id);
    }).toList();
    if (due.isEmpty) return;
    _shown.addAll(due.map((doc) => doc.id));
    _showing = true;
    SystemSound.play(SystemSoundType.alert);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Payment due'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final sale in due)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '${sale.data()['customerName'] ?? 'Walk-in'} · '
                    '${formatPeso((sale.data()['balanceCentavos'] as num).toInt())}\n'
                    'Due ${DateFormat('MMM d, yyyy').format((sale.data()['paymentDueDate'] as Timestamp).toDate())}',
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Dismiss'),
          ),
        ],
      ),
    ).whenComplete(() {
      _showing = false;
      if (mounted) _check();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
