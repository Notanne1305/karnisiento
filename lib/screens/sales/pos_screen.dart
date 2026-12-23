import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:karnisiento/services/cloudinary_service.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/customer.dart';
import 'package:karnisiento/widgets/customer_picker.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/models/transaction.dart' as sales_model;
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/services/fifo_sale_pricing.dart';
import 'package:karnisiento/services/sales_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/utils/stock_fifo.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _paidController = TextEditingController(text: '0.00');
  final _quantities = <String, double>{};
  final _quantityControllers = <String, TextEditingController>{};
  final _manualPrices = <String, TextEditingController>{};
  final _selectedPieceIndices = <String, Map<String, Set<int>>>{};
  DateTime _dueDate = DateUtils.dateOnly(
    DateTime.now().add(const Duration(days: 7)),
  );
  bool _saving = false;
  Customer? _customer;
  int _step = 0;
  String _method = 'Cash';
  XFile? _paymentPhoto;
  Uint8List? _paymentPhotoBytes;
  String? _uploadedPhotoUrl;
  bool _gcashVerified = false;
  bool _receivedEdited = false;
  final _referenceController = TextEditingController();
  final _selected = <String>{};
  final _productSearch = TextEditingController();
  String _searchQuery = '';
  late final Stream<List<Product>> _productsStream;
  late final Stream<List<InventoryBatch>> _batchesStream;

  @override
  void initState() {
    super.initState();
    final service = context.read<InventoryService>();
    _productsStream = service.watchActiveProducts();
    _batchesStream = service.watchActiveBatches();
  }

  @override
  void dispose() {
    _productSearch.dispose();
    _paidController.dispose();
    _referenceController.dispose();
    for (final controller in _quantityControllers.values) {
      controller.dispose();
    }
    for (final controller in _manualPrices.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _quantityController(Product product) =>
      _quantityControllers.putIfAbsent(product.id, TextEditingController.new);

  int _databasePrice(Product product, List<InventoryBatch> batches) =>
      fifoCurrentPrice(product, batches);

  int _sellingPrice(Product product, List<InventoryBatch> batches) {
    final next = fifoLotsForProduct(product.id, batches).firstOrNull;
    if ((next?.pricePerKgCentavos ?? 0) > 0) return next!.pricePerKgCentavos!;
    final manual = _manualPrices[product.id];
    if (manual == null) return _databasePrice(product, batches);
    final amount = double.tryParse(manual.text.trim());
    return amount != null && amount.isFinite && amount > 0
        ? (amount * 100).round()
        : 0;
  }

  int _fallbackPrice(Product product) {
    final manual = _manualPrices[product.id];
    if (manual != null) {
      final value = double.tryParse(manual.text.trim());
      return value != null && value.isFinite && value > 0
          ? (value * 100).round()
          : 0;
    }
    return product.pricePerKgCentavos > 0
        ? product.pricePerKgCentavos
        : product.lastPricePerKgCentavos ?? 0;
  }

  List<sales_model.TransactionItem> _saleItems(
    Product product,
    double quantity,
    List<InventoryBatch> batches,
  ) {
    if (!product.isPieceBased) {
      return fifoSaleItems(
        product: product,
        lots: batches,
        quantity: quantity,
        fallbackPricePerKg: _fallbackPrice(product),
      );
    }
    final selections = _selectedPieceIndices[product.id] ?? const <String, Set<int>>{};
    final selectedCount = selections.values.fold<int>(0, (sum, indices) => sum + indices.length);
    if (selectedCount != quantity.toInt() || selectedCount == 0) {
      throw StateError('Choose the pieces you want for ${product.name}.');
    }
    final items = <sales_model.TransactionItem>[];
    for (final lot in fifoLotsForProduct(product.id, batches)) {
      final selectedIndices = selections[lot.id];
      if (selectedIndices == null || selectedIndices.isEmpty) continue;
      final indices = selectedIndices.toList()..sort();
      final availableWeights = _availablePieceWeights(
        lot,
        fallbackAvgKg: product.avgKgPerPiece,
      );
      if (indices.any((index) => index < 0 || index >= availableWeights.length)) {
        throw StateError('Piece availability changed. Choose the pieces again.');
      }
      final weights = indices.map((index) => availableWeights[index]).toList();
      final price = (lot.pricePerKgCentavos ?? 0) > 0
          ? lot.pricePerKgCentavos!
          : _fallbackPrice(product);
      if (price <= 0) throw StateError('Set a selling price for ${product.name}.');
      items.add(sales_model.TransactionItem(
        productId: product.id,
        productName: product.name,
        sellUnit: product.sellUnit,
        quantity: indices.length.toDouble(),
        estimatedWeightKg: weights.fold<double>(0, (sum, weight) => sum + weight),
        pricePerKgCentavos: price,
        lotId: lot.id,
        costBasisPerKgCentavos: lot.costBasisPerKgCentavos,
        pieceIndexes: indices,
        pieceWeightsKg: weights,
      ));
    }
    if (items.fold<int>(0, (sum, item) => sum + item.quantity.toInt()) != selectedCount) {
      throw StateError('Piece availability changed. Choose the pieces again.');
    }
    return items;
  }

  int _saleTotalCentavos(
    List<Product> products,
    List<InventoryBatch> batches,
  ) {
    var total = 0;
    for (final product in products) {
      final quantity =
          double.tryParse(_quantityController(product).text.trim()) ?? 0;
      if (!quantity.isFinite || quantity <= 0) continue;
      if (!product.isPieceBased) {
        try {
          total += _saleItems(product, quantity, batches).fold<int>(
            0,
            (sum, item) => sum + item.lineTotalCentavos,
          );
        } catch (_) {}
        continue;
      }

      final selectedByLot =
          _selectedPieceIndices[product.id] ?? const <String, Set<int>>{};
      final selectedWeightByLot = <String, double>{};
      for (final piece in _pieceOptions(product, batches)) {
        if (selectedByLot[piece.lotId]?.contains(piece.index) ?? false) {
          selectedWeightByLot.update(
            piece.lotId,
            (weight) => weight + piece.weightKg,
            ifAbsent: () => piece.weightKg,
          );
        }
      }
      final lots = {
        for (final lot in fifoLotsForProduct(product.id, batches)) lot.id: lot,
      };
      for (final entry in selectedWeightByLot.entries) {
        final lot = lots[entry.key];
        final price = (lot?.pricePerKgCentavos ?? 0) > 0
            ? lot!.pricePerKgCentavos!
            : _fallbackPrice(product);
        total += (entry.value * price).round();
      }
    }
    return total;
  }

  int _moneyInCentavos(String value) {
    final parsed = double.tryParse(value.trim());
    if (parsed == null || !parsed.isFinite || parsed < 0) {
      throw const FormatException('Enter a valid amount paid.');
    }
    return (parsed * 100).round();
  }

  Future<void> _pickPaymentPhoto(ImageSource source) async {
    try {
      final photo = await ImagePicker().pickImage(
        source: source,
        imageQuality: 80,
      );
      if (!mounted || photo == null) return;
      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      setState(() {
        _paymentPhoto = photo;
        _paymentPhotoBytes = bytes;
        _uploadedPhotoUrl = null;
        _gcashVerified = false;
      });
    } catch (_) {
      _showMessage('Could not open the photo picker.');
    }
  }

  Future<void> _submit(
    List<Product> products,
    List<InventoryBatch> batches,
  ) async {
    if (_quantities.values.any((quantity) => quantity < 0)) {
      _showMessage('Quantity cannot be negative.');
      return;
    }
    final selected = products
        .where((product) => (_quantities[product.id] ?? 0) > 0)
        .toList();
    for (final product in selected) {
      if (_sellingPrice(product, batches) <= 0) {
        _showMessage(
          'Please set a selling price for ${product.name} in the Pricing screen first.',
        );
        return;
      }
    }
    if (selected.isEmpty) {
      _showMessage('Add at least one product to the transaction.');
      return;
    }
    final stockByProduct = <String, double>{};
    for (final batch in batches) {
      if (!batch.isArchived) {
        stockByProduct.update(
          batch.productId,
          (quantity) => quantity + batch.remainingQuantity,
          ifAbsent: () => batch.remainingQuantity,
        );
      }
    }

    try {
      final items = selected.expand((product) {
        final quantity = _quantities[product.id]!;
        if (product.isPieceBased && quantity % 1 != 0) {
          throw FormatException(
            'Enter a whole number of pieces for ${product.name}.',
          );
        }
        if (quantity > (stockByProduct[product.id] ?? 0)) {
          throw FormatException('Not enough ${product.name} in stock.');
        }
        return _saleItems(product, quantity, batches);
      }).toList();
      final total = items.fold<int>(
        0,
        (runningTotal, item) => runningTotal + item.lineTotalCentavos,
      );
      final received = _moneyInCentavos(_paidController.text);
      if (_method == 'GCash' &&
          (received > total || _paymentPhoto == null || !_gcashVerified)) {
        throw const FormatException(
          'Check the GCash amount, photo and verification.',
        );
      }
      final amountPaid = received > total ? total : received;

      setState(() => _saving = true);
      if (_method == 'GCash' && _uploadedPhotoUrl == null) {
        final upload = await CloudinaryService().uploadPaymentPhoto(
          _paymentPhoto!,
        );
        _uploadedPhotoUrl = upload.url;
      }
      if (!mounted) return;
      final receipt = await context.read<SalesService>().completeTransaction(
        items: items,
        amountPaidCentavos: amountPaid,
        customerId: _customer?.id,
        paymentMethod: _method,
        paymentDueDate: amountPaid < total ? _dueDate : null,
        cashReceivedCentavos: _method == 'Cash' ? received : null,
        paymentReference:
            _method == 'GCash' && _referenceController.text.trim().isNotEmpty
            ? _referenceController.text.trim()
            : null,
        paymentPhotoUrl: _method == 'GCash' ? _uploadedPhotoUrl : null,
      );
      if (!mounted) return;
      Navigator.pushReplacementNamed(
        context,
        AppRoutes.receipt,
        arguments: receipt,
      );
    } on FormatException catch (error) {
      _showMessage(error.message);
    } on FirebaseException catch (error) {
      _showMessage(
        'Could not save transaction: ${error.message ?? error.code}',
      );
    } on StateError catch (error) {
      _showMessage(error.message);
    } on ArgumentError catch (error) {
      _showMessage(error.message?.toString() ?? 'The transaction is invalid.');
    } catch (_) {
      _showMessage(
        'Could not save the transaction or payment photo. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _onQuantityChanged(Product product, String value) {
    final quantity = double.tryParse(value) ?? 0;
    setState(() => _quantities[product.id] = quantity);
  }

  double _availableQuantity(Product product, List<InventoryBatch> batches) {
    final productBatches = batches.where(
      (batch) => batch.productId == product.id && !batch.isArchived,
    );
    if (!product.isPieceBased) {
      return productBatches.fold(
        0,
        (total, batch) => total + batch.remainingQuantity,
      );
    }
    return _pieceOptions(product, productBatches.toList()).length.toDouble();
  }

  List<double> _availablePieceWeights(
    InventoryBatch lot, {
    double? fallbackAvgKg,
  }) {
    final count = lot.remainingQuantity.floor();
    final remainingWeights = lot.remainingPieceWeightsKg;
    if (remainingWeights.isNotEmpty) {
      return remainingWeights.take(count).toList();
    }
    if (lot.pieceWeightsKg.isNotEmpty) {
      return lot.pieceWeightsKg.take(count).toList();
    }
    final average = lot.avgKgPerPiece ?? fallbackAvgKg;
    if (average != null && average.isFinite && average > 0) {
      return List<double>.filled(count, average);
    }
    return const [];
  }

  List<_PieceOption> _pieceOptions(Product product, List<InventoryBatch> batches) {
    var number = 0;
    final options = <_PieceOption>[];
    for (final lot in fifoLotsForProduct(product.id, batches)) {
      final weights = _availablePieceWeights(
        lot,
        fallbackAvgKg: product.avgKgPerPiece,
      );
      for (var index = 0; index < weights.length; index++) {
        options.add(_PieceOption(
          lotId: lot.id,
          index: index,
          number: ++number,
          weightKg: weights[index],
        ));
      }
    }
    return options;
  }

  double _selectedPieceWeight(Product product, List<InventoryBatch> batches) {
    final selectedByLot = _selectedPieceIndices[product.id] ?? const <String, Set<int>>{};
    return _pieceOptions(product, batches).where((option) =>
      selectedByLot[option.lotId]?.contains(option.index) ?? false,
    ).fold<double>(0, (sum, option) => sum + option.weightKg);
  }

  Future<void> _chooseCustomer() async {
    final result = await CustomerPicker.show(context);
    if (mounted && result != null && result.chosen) {
      setState(() => _customer = result.customer);
    }
  }

  Future<void> _pickDeadline() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 3650)),
      initialDate: _dueDate.isBefore(today) ? today : _dueDate,
    );
    if (!mounted || date == null) return;
    setState(() => _dueDate = DateUtils.dateOnly(date));
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Product>>(
    stream: _productsStream,
    builder: (context, ps) => StreamBuilder<List<InventoryBatch>>(
      stream: _batchesStream,
      builder: (context, bs) {
        final error = ps.error ?? bs.error;
        if (error != null) {
          return Scaffold(
            body: Center(child: Text('Could not load sales: $error')),
          );
        }
        if (!ps.hasData || !bs.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final products = ps.data!;
        final batches = bs.data!;
        final visibleProducts =
            products
                .where(
                  (product) =>
                      product.name.toLowerCase().contains(_searchQuery),
                )
                .toList()
              ..sort((a, b) {
                final aLots = fifoLotsForProduct(a.id, batches);
                final bLots = fifoLotsForProduct(b.id, batches);
                if (aLots.isEmpty != bLots.isEmpty) {
                  return aLots.isEmpty ? 1 : -1;
                }
                if (aLots.isNotEmpty && bLots.isNotEmpty) {
                  final order = compareInventoryLots(aLots.first, bLots.first);
                  if (order != 0) return order;
                }
                return a.name.toLowerCase().compareTo(b.name.toLowerCase());
              });
        final selected = products
            .where((p) => _selected.contains(p.id))
            .toList();
        final total = _saleTotalCentavos(selected, batches);
        final parsedPaid = double.tryParse(_paidController.text.trim());
        final received =
            parsedPaid != null && parsedPaid.isFinite && parsedPaid >= 0
            ? (parsedPaid * 100).round()
            : -1;
        final paid = received < 0
            ? 0
            : received > total
            ? total
            : received;
        final change = _method == 'Cash' && received > total
            ? received - total
            : 0;
        void refreshSuggestedAmount() {
          if (_receivedEdited) return;
          final suggested = _saleTotalCentavos(selected, batches);
          _paidController.text = (suggested / 100).toStringAsFixed(2);
        }

        void next() {
          if (_step == 1 && selected.isEmpty) {
            _showMessage('Choose at least one product.');
            return;
          }
          if (_step == 2) {
            for (final p in selected) {
              final q = double.tryParse(_quantityController(p).text) ?? 0;
              if (!q.isFinite ||
                  q <= 0 ||
                  q > _availableQuantity(p, batches) ||
                  (p.isPieceBased && q % 1 != 0) ||
                  _sellingPrice(p, batches) <= 0) {
                _showMessage(p.isPieceBased && q <= 0
                    ? 'Choose at least one piece of ${p.name}.'
                    : 'Enter a valid quantity for ${p.name}.');
                return;
              }
              try {
                _saleItems(p, q, batches);
              } on StateError catch (error) {
                _showMessage(error.message);
                return;
              }
            }
            if (received < 0 || (_method == 'GCash' && received > total)) {
              _showMessage('Enter a valid amount received.');
              return;
            }
            if (_method == 'GCash' &&
                (_paymentPhoto == null || !_gcashVerified)) {
              _showMessage(
                'Add the GCash reference photo and verify the payment.',
              );
              return;
            }
            if (paid < total &&
                DateUtils.dateOnly(_dueDate)
                    .isBefore(DateUtils.dateOnly(DateTime.now()))) {
              _showMessage('Choose today or a future payment deadline.');
              return;
            }
          }
          if (_step == 3) {
            _submit(products, batches);
            return;
          }
          setState(() {
            _step++;
            if (_step == 2) {
              _method = 'Cash';
              _receivedEdited = false;
              _paymentPhoto = null;
              _paymentPhotoBytes = null;
              _uploadedPhotoUrl = null;
              _gcashVerified = false;
              _referenceController.clear();
              _paidController.text = (total / 100).toStringAsFixed(2);
            }
          });
        }

        const titles = ['Customer', 'Products', 'Payment', 'Summary'];
        return PopScope<Object?>(
          canPop: _step == 0 && !_saving,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && !_saving && _step > 0) setState(() => _step--);
          },
          child: Scaffold(
            appBar: const KarniAppBar(title: 'New Transaction'),
            body: SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        Text(
                          'Step ${_step + 1}: ${titles[_step]}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            for (var i = 0; i < 4; i++)
                              Expanded(
                                child: Container(
                                  height: 4,
                                  margin: const EdgeInsets.only(right: 4),
                                  decoration: BoxDecoration(
                                    color: i <= _step
                                        ? AppColors.primary
                                        : AppColors.photoPlaceholder,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (_step == 0)
                          SectionCard(
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.person_outline),
                              title: Text(
                                _customer?.name ?? 'Walk-in customer',
                              ),
                              subtitle: const Text('Customer for this sale'),
                              trailing: TextButton(
                                onPressed: _chooseCustomer,
                                child: const Text('Choose'),
                              ),
                            ),
                          ),
                        if (_step == 1) ...[
                          TextField(
                            controller: _productSearch,
                            decoration: InputDecoration(
                              hintText: 'Search products',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: _searchQuery.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear search',
                                      icon: const Icon(Icons.clear),
                                      onPressed: () => setState(() {
                                        _productSearch.clear();
                                        _searchQuery = '';
                                      }),
                                    ),
                            ),
                            onChanged: (value) => setState(
                              () => _searchQuery = value.trim().toLowerCase(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (visibleProducts.isEmpty)
                            const Center(child: Text('No matching products.')),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final columns = constraints.maxWidth >= 800
                                  ? 4
                                  : 2;
                              final cardWidth =
                                  (constraints.maxWidth - (columns - 1) * 10) /
                                  columns;
                              return GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      mainAxisSpacing: 10,
                                      crossAxisSpacing: 10,
                                      mainAxisExtent: cardWidth + 84,
                                    ),
                                itemCount: visibleProducts.length,
                                itemBuilder: (context, index) {
                                  final p = visibleProducts[index];
                                  final stock = _availableQuantity(p, batches);
                                  final price = _sellingPrice(p, batches);
                                  final chosen = _selected.contains(p.id);
                                  return _PosProductCard(
                                    product: p,
                                    size: cardWidth - 20,
                                    stock: stock,
                                    price: price,
                                    selected: chosen,
                                    onTap: stock <= 0
                                        ? null
                                        : () => setState(() {
                                            if (chosen) {
                                              _selected.remove(p.id);
                                              _quantityController(p).clear();
                                              _quantities.remove(p.id);
                                              _selectedPieceIndices.remove(p.id);
                                            } else {
                                              _selected.add(p.id);
                                              final initial = p.isPieceBased
                                                  ? 0.0
                                                  : stock < 1 ? stock : 1.0;
                                              _quantityController(p).text = initial == 0
                                                  ? '' : initial.toString();
                                              _quantities[p.id] = initial;
                                            }
                                          }),
                                  );
                                },
                              );
                            },
                          ),
                        ],
                        if (_step == 2) ...[
                          for (final p in selected)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: SectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        ProductPhoto(
                                          photoUrl: p.photoUrl,
                                          name: p.name,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${formatPeso(_sellingPrice(p, batches))}/kg',
                                                style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Discard ${p.name}',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: _saving ? null : () {
                                            setState(() {
                                              _selected.remove(p.id);
                                              _quantities.remove(p.id);
                                              _quantityController(p).clear();
                                              _selectedPieceIndices.remove(p.id);
                                            });
                                            refreshSuggestedAmount();
                                          },
                                          icon: const Icon(Icons.close),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 4),
                                      child: p.isPieceBased
                                          ? Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'Choose pieces · ${_quantityController(p).text.isEmpty ? 0 : int.tryParse(_quantityController(p).text) ?? 0} selected',
                                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                                ),
                                                const SizedBox(height: 8),
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 8,
                                                  children: [
                                                    for (final option in _pieceOptions(p, batches))
                                                      ChoiceChip(
                                                        label: Text('${p.name} ${option.number} · ${option.weightKg.toStringAsFixed(2)} kg'),
                                                        selected: _selectedPieceIndices[p.id]?[option.lotId]?.contains(option.index) ?? false,
                                                        selectedColor: AppColors.primary,
                                                        labelStyle: TextStyle(
                                                          color: (_selectedPieceIndices[p.id]?[option.lotId]?.contains(option.index) ?? false)
                                                              ? AppColors.onPrimary
                                                              : AppColors.text,
                                                        ),
                                                        onSelected: _saving ? null : (selectedPiece) {
                                                          setState(() {
                                                            final byLot = _selectedPieceIndices.putIfAbsent(p.id, () => {});
                                                            final indices = byLot.putIfAbsent(option.lotId, () => <int>{});
                                                            if (selectedPiece) {
                                                              indices.add(option.index);
                                                            } else {
                                                              indices.remove(option.index);
                                                            }
                                                            if (indices.isEmpty) byLot.remove(option.lotId);
                                                            final count = byLot.values.fold<int>(0, (sum, values) => sum + values.length);
                                                            _quantities[p.id] = count.toDouble();
                                                            _quantityController(p).text = count == 0 ? '' : '$count';
                                                          });
                                                          refreshSuggestedAmount();
                                                        },
                                                      ),
                                                  ],
                                                ),
                                                if (_pieceOptions(p, batches).isEmpty)
                                                  const Padding(
                                                    padding: EdgeInsets.only(top: 6),
                                                    child: Text('No individually weighed pieces are available.'),
                                                  ),
                                              ],
                                            )
                                          : TextField(
                                              controller: _quantityController(p),
                                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                              inputFormatters: [DecimalTextInputFormatter()],
                                              decoration: InputDecoration(labelText: 'Quantity (${p.sellUnit})'),
                                              onChanged: (v) {
                                                _onQuantityChanged(p, v);
                                                refreshSuggestedAmount();
                                              },
                                            ),
                                    ),
                                    if (p.isPieceBased && (_quantities[p.id] ?? 0) > 0)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Text(
                                          'Selected weight: ${_selectedPieceWeight(p, batches).toStringAsFixed(2)} kg',
                                          style: const TextStyle(color: AppColors.textMuted),
                                        ),
                                      )
                                    else if (!p.isPieceBased)
                                      for (final allocation in fifoPreview(
                                        p.id,
                                        batches,
                                        double.tryParse(_quantityController(p).text) ?? 0,
                                      ))
                                        Text(
                                          'Batch ${allocation.lot.batchId ?? allocation.lot.referenceId ?? allocation.lot.id} · ${allocation.quantity.toStringAsFixed(2)} kg · ${formatPeso((allocation.lot.pricePerKgCentavos ?? 0) > 0 ? allocation.lot.pricePerKgCentavos! : _fallbackPrice(p))}/kg',
                                          style: const TextStyle(color: AppColors.textMuted),
                                        ),
                                    if (_databasePrice(p, batches) <= 0) ...[
                                      const SizedBox(height: 8),
                                      TextField(
                                        controller: _manualPrices.putIfAbsent(
                                          p.id,
                                          TextEditingController.new,
                                        ),
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                              decimal: true,
                                            ),
                                        decoration: const InputDecoration(
                                          labelText: 'Selling price per kg',
                                          prefixText: '₱ ',
                                          helperText: 'For this sale only',
                                        ),
                                        onChanged: (_) {
                                          refreshSuggestedAmount();
                                          setState(() {});
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          SectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Payment method',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    for (final method in ['Cash', 'GCash'])
                                      ChoiceChip(
                                        label: Text(method),
                                        selected: _method == method,
                                        selectedColor: AppColors.primary,
                                        labelStyle: TextStyle(
                                          color: _method == method
                                              ? AppColors.onPrimary
                                              : AppColors.text,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        onSelected: (_) => setState(() {
                                          _method = method;
                                          _receivedEdited = false;
                                          _paidController.text = (total / 100)
                                              .toStringAsFixed(2);
                                        }),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.07,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      const Expanded(
                                        child: Text(
                                          'Total due',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        formatPeso(total),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge
                                            ?.copyWith(
                                              color: AppColors.primary,
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _paidController,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  onChanged: (_) =>
                                      setState(() => _receivedEdited = true),
                                  decoration: const InputDecoration(
                                    labelText: 'Amount received',
                                    prefixText: '₱ ',
                                  ),
                                ),
                                const SizedBox(height: 10),
                                if (_method == 'Cash')
                                  Text('Change: ${formatPeso(change)}'),
                                if (_method == 'GCash') ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceSubtle,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: AppColors.border),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        TextField(
                                          controller: _referenceController,
                                          decoration: const InputDecoration(
                                            labelText: 'GCash reference number (optional)',
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            OutlinedButton.icon(
                                              onPressed: () => _pickPaymentPhoto(ImageSource.camera),
                                              icon: const Icon(Icons.camera_alt_outlined),
                                              label: const Text('Take photo'),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: () => _pickPaymentPhoto(ImageSource.gallery),
                                              icon: const Icon(Icons.photo_library_outlined),
                                              label: const Text('Choose photo'),
                                            ),
                                          ],
                                        ),
                                        if (_paymentPhotoBytes != null) ...[
                                          const SizedBox(height: 12),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(10),
                                            child: Container(
                                              width: double.infinity,
                                              height: 200,
                                              color: AppColors.photoPlaceholder,
                                              padding: const EdgeInsets.all(8),
                                              child: Image.memory(
                                                _paymentPhotoBytes!,
                                                fit: BoxFit.contain,
                                                errorBuilder: (_, _, _) => const Center(
                                                  child: Text('Could not preview this photo.'),
                                                ),
                                              ),
                                            ),
                                          ),
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: TextButton.icon(
                                              onPressed: () => setState(() {
                                                _paymentPhoto = null;
                                                _paymentPhotoBytes = null;
                                                _uploadedPhotoUrl = null;
                                                _gcashVerified = false;
                                              }),
                                              icon: const Icon(Icons.delete_outline),
                                              label: const Text('Remove photo'),
                                            ),
                                          ),
                                        ],
                                        CheckboxListTile(
                                          contentPadding: EdgeInsets.zero,
                                          value: _gcashVerified,
                                          onChanged: _paymentPhoto == null
                                              ? null
                                              : (value) => setState(() => _gcashVerified = value ?? false),
                                          title: const Text('I verified the payment in GCash Transactions'),
                                          controlAffinity: ListTileControlAffinity.leading,
                                        ),
                                        const Text(
                                          'Check the actual transaction in your GCash account. A photo alone does not confirm payment.',
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                if (paid < total) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    'Debt balance: ${formatPeso(total - paid)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _pickDeadline,
                                    icon: const Icon(Icons.calendar_today),
                                    label: Text(
                                      'Due ${DateFormat('MMM d, yyyy').format(_dueDate)}',
                                    ),
                                  ),
                                  const Text(
                                    'An in-app reminder appears when payment is due.',
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        if (_step == 3)
                          SectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_customer?.name ?? 'Walk-in customer'),
                                Text('Payment: $_method'),
                                Text('Amount paid: ${formatPeso(paid)}'),
                                if (_method == 'Cash') ...[
                                  Text(
                                    'Cash received: ${formatPeso(received < 0 ? 0 : received)}',
                                  ),
                                  Text('Change: ${formatPeso(change)}'),
                                ],
                                if (total > paid)
                                  Text(
                                    'Due: ${DateFormat('MMM d, yyyy').format(_dueDate)}',
                                  ),
                                const Divider(),
                                for (final p in selected)
                                  Text(
                                    p.isPieceBased
                                        ? '${p.name}: ${_quantityController(p).text} pcs · ${_selectedPieceWeight(p, batches).toStringAsFixed(2)} kg'
                                        : '${p.name}: ${_quantityController(p).text} ${p.sellUnit}',
                                  ),
                                Text(
                                  'Total: ${formatPeso(total)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 20,
                                  ),
                                ),
                                Text('Balance: ${formatPeso(total - paid)}'),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_step == 3)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.onPrimary,
                              minimumSize: const Size.fromHeight(54),
                            ),
                            onPressed: _saving ? null : next,
                            icon: const Icon(Icons.check_circle_outline),
                            label: Text(
                              _saving ? 'Saving…' : 'Confirm Transaction',
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            bottomNavigationBar: _step == 3
                ? null
                : SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          if (_step > 0) ...[
                            OutlinedButton(
                              onPressed: _saving
                                  ? null
                                  : () => setState(() => _step--),
                              child: const Text('Back'),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _saving ? null : next,
                              child: const Text('Continue'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        );
      },
    ),
  );
}

typedef NewTransactionScreen = PosScreen;

class _PosProductCard extends StatelessWidget {
  const _PosProductCard({
    required this.product,
    required this.size,
    required this.stock,
    required this.price,
    required this.selected,
    required this.onTap,
  });

  final Product product;
  final double size;
  final double stock;
  final int price;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final unavailable = stock <= 0;
    final card = Material(
      color: selected ? AppColors.photoPlaceholder : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.photoPlaceholder,
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ProductPhoto(
                    photoUrl: product.photoUrl,
                    name: product.name,
                    size: size,
                    radius: 12,
                  ),
                  if (selected)
                    const Positioned(
                      top: 6,
                      right: 6,
                      child: CircleAvatar(
                        radius: 13,
                        backgroundColor: AppColors.primary,
                        child: Icon(Icons.check, color: Colors.white, size: 18),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    price > 0 ? formatPeso(price) : 'No price',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                unavailable
                    ? 'Out of stock'
                    : '${stock.toStringAsFixed(stock % 1 == 0 ? 0 : 2)} ${product.sellUnit} in stock',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
              if (price <= 0 && !unavailable)
                const Text(
                  'Set a selling price first',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
            ],
          ),
        ),
      ),
    );
    if (!unavailable) return card;
    return Opacity(
      opacity: 0.65,
      child: ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: card,
      ),
    );
  }
}

class _PieceOption {
  const _PieceOption({
    required this.lotId,
    required this.index,
    required this.number,
    required this.weightKg,
  });

  final String lotId;
  final int index;
  final int number;
  final double weightKg;
}
