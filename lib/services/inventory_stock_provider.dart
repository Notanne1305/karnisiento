import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/stock_fifo.dart';

enum InventoryView { stock, batches }

class InventoryArguments {
  const InventoryArguments({
    this.view = InventoryView.stock,
    this.filter = 'All',
  });
  final InventoryView view;
  final String filter;
}

enum StockStatus { out, low, healthy }

DateTime stockLotDate(InventoryBatch lot) => inventoryLotReceivedAt(lot);

int compareStockLots(InventoryBatch a, InventoryBatch b) {
  return compareInventoryLots(a, b);
}

bool isDepletedBatch(List<InventoryBatch> lots) =>
    lots.isNotEmpty && lots.every((lot) => lot.remainingQuantity <= 0.000001);

class ProductStock {
  const ProductStock(this.product, this.lots);
  final Product product;
  final List<InventoryBatch> lots;

  double get quantity =>
      lots.fold(0, (sum, lot) => sum + lot.remainingQuantity);
  double get weight => lots.fold(0, (sum, lot) {
    if (lot.remainingPieceWeightsKg.isNotEmpty) {
      return sum + lot.remainingPieceWeightsKg.fold<double>(0, (weight, piece) => weight + piece);
    }
    return sum + lot.remainingQuantity * (lot.avgKgPerPiece ?? product.avgKgPerPiece ?? 0);
  });
  StockStatus get status => quantity <= 0
      ? StockStatus.out
      : quantity <= product.lowStockKg
      ? StockStatus.low
      : StockStatus.healthy;
  double get level => product.lowStockKg > 0
      ? (quantity / (3 * product.lowStockKg)).clamp(0.0, 1.0)
      : quantity > 0
      ? 1
      : 0;
}

sealed class InventoryStockState {
  const InventoryStockState();
}

class InventoryStockLoading extends InventoryStockState {
  const InventoryStockLoading();
}

class InventoryStockError extends InventoryStockState {
  const InventoryStockError(this.error);
  final Object error;
}

class InventoryStockData extends InventoryStockState {
  const InventoryStockData(this.items, this.suppliers, this.isFromCache);
  final List<ProductStock> items;
  final Map<String, String> suppliers;
  final bool isFromCache;
}

class InventoryStockProvider extends ChangeNotifier {
  InventoryStockProvider(this.service) {
    _subscribe();
  }

  final InventoryService service;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _batchSubscriptions = <StreamSubscription<dynamic>>[];
  List<Product>? _products;
  List<InventoryBatch>? _lots;
  List<InventoryBatch>? batches;
  List<LivePigRegistration>? pending;
  Map<String, String> supplierNames = const {};
  Object? error;
  Object? batchError;
  bool isFromCache = false;
  bool _batchesStarted = false;
  bool _disposed = false;

  bool get loading => error == null && (_products == null || _lots == null);
  InventoryStockState get state {
    if (error != null) return InventoryStockError(error!);
    if (loading) return const InventoryStockLoading();
    return InventoryStockData(stock, supplierNames, isFromCache);
  }

  bool get batchesLoading =>
      batchError == null &&
      (batches == null || pending == null || _products == null);
  Map<String, Product> get products => {
    for (final product in _products ?? const <Product>[]) product.id: product,
  };

  List<ProductStock> get stock {
    final grouped = <String, List<InventoryBatch>>{};
    for (final lot in _lots ?? const <InventoryBatch>[]) {
      grouped.putIfAbsent(lot.productId, () => []).add(lot);
    }
    final result = [
      for (final product in _products ?? const <Product>[])
        ProductStock(
          product,
          (grouped[product.id] ?? [])..sort(compareStockLots),
        ),
    ];
    result.sort((a, b) {
      if (a.lots.isEmpty != b.lots.isEmpty) return a.lots.isEmpty ? 1 : -1;
      if (a.lots.isNotEmpty && b.lots.isNotEmpty) {
        final fifo = compareStockLots(a.lots.first, b.lots.first);
        if (fifo != 0) return fifo;
      }
      return a.product.name.toLowerCase().compareTo(
        b.product.name.toLowerCase(),
      );
    });
    return result;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _subscribe() {
    _subscriptions.add(
      service.watchActiveProducts().listen(
        (value) {
          _products = value;
          _notify();
        },
        onError: (Object e) {
          error = e;
          _notify();
        },
      ),
    );
    _subscriptions.add(
      service.watchStockLots().listen(
        (value) {
          _lots = value.lots;
          isFromCache = value.isFromCache;
          _notify();
        },
        onError: (Object e) {
          error = e;
          _notify();
        },
      ),
    );
    _subscriptions.add(
      service.watchSuppliers().listen((value) {
        supplierNames = {
          for (final supplier in value) supplier.id: supplier.name,
        };
        _notify();
      }, onError: (Object _) {}),
    );
  }

  void loadBatches() {
    if (_batchesStarted) return;
    _batchesStarted = true;
    _batchSubscriptions.add(
      service.watchActiveBatches().listen(
        (value) {
          batches = value;
          _notify();
        },
        onError: (Object e) {
          batchError = e;
          _notify();
        },
      ),
    );
    _batchSubscriptions.add(
      service.watchPendingLivePigRegistrations().listen(
        (value) {
          pending = value;
          _notify();
        },
        onError: (Object e) {
          batchError = e;
          _notify();
        },
      ),
    );
  }

  void refresh() {
    for (final subscription in [..._subscriptions, ..._batchSubscriptions]) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    _batchSubscriptions.clear();
    final reloadBatches = _batchesStarted;
    _batchesStarted = false;
    _products = null;
    _lots = null;
    batches = null;
    pending = null;
    error = null;
    batchError = null;
    _subscribe();
    if (reloadBatches) loadBatches();
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final subscription in [..._subscriptions, ..._batchSubscriptions]) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
