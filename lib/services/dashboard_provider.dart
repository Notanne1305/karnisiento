import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:karnisiento/models/dashboard_data.dart';
import 'package:karnisiento/services/dashboard_service.dart';

/// Exposes [DashboardState] for the Home dashboard.
class DashboardProvider extends ChangeNotifier {
  DashboardProvider(this._service) {
    _subscriptions.addAll([
      _service.watchTransactionChanges().listen((_) => load(refresh: true)),
      _service.watchPaymentChanges().listen((_) => load(refresh: true)),
    ]);
  }

  final DashboardService _service;

  DashboardState _state = const DashboardState.loading();
  DashboardState get state => _state;

  bool _isLoadingInFlight = false;
  bool _refreshQueued = false;
  final List<StreamSubscription<void>> _subscriptions = [];

  Future<void> load({bool refresh = false}) async {
    if (_isLoadingInFlight) {
      if (refresh) _refreshQueued = true;
      return;
    }
    _isLoadingInFlight = true;

    if (!refresh || !_state.hasData) {
      _state = DashboardState.loading(previousData: _state.data);
      notifyListeners();
    }

    try {
      final data = await _service.fetchDashboard();
      _state = DashboardState.data(data);
    } on FirebaseException catch (error) {
      _state = DashboardState.error(
        error.message?.trim().isNotEmpty == true
            ? error.message!
            : 'Could not load dashboard (${error.code}).',
        previousData: refresh ? _state.data : null,
      );
    } catch (error) {
      _state = DashboardState.error(
        'Could not load dashboard. Please try again.',
        previousData: refresh ? _state.data : null,
      );
    } finally {
      _isLoadingInFlight = false;
      notifyListeners();
      if (_refreshQueued) {
        _refreshQueued = false;
        unawaited(load(refresh: true));
      }
    }
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
