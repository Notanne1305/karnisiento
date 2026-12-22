import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/services/live_pig_draft_provider.dart';
import 'package:karnisiento/services/pricing_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/expected_sales_card.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class SetPricesScreen extends StatefulWidget {
  const SetPricesScreen({super.key});

  @override
  State<SetPricesScreen> createState() => _SetPricesScreenState();
}

class _SetPricesScreenState extends State<SetPricesScreen> {
  late final Stream<List<Product>> _productsStream;
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, TextEditingController> _averageControllers = {};
  final Map<String, GlobalKey> _cardKeys = {};
  final Map<String, String?> _errors = {};
  final Map<String, String> _previousPrices = {};
  String? _expandedProductId;
  bool _saving = false;
  List<Product> _products = const [];

  @override
  void initState() {
    super.initState();
    final draft = context.read<LivePigDraftProvider>();
    draft.setCurrentStep(4);
    _productsStream = context.read<InventoryService>().watchActiveProducts();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    for (final controller in _averageControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _controller(
    Product product,
    LivePigDraftProvider draft,
  ) => _controllers.putIfAbsent(
    product.id,
    () => TextEditingController(
      text:
          draft.priceInputs[product.id] ??
          (product.lastPricePerKgCentavos == null
              ? ''
              : LivePigDraftProvider.centavosToInput(
                  product.lastPricePerKgCentavos!,
                )),
    ),
  );

  TextEditingController _averageController(Product product) =>
      _averageControllers.putIfAbsent(
        product.id,
        () => TextEditingController(
          text: product.avgKgPerPiece?.toString() ?? '',
        ),
      );

  double _weightKgFor(Product product, LivePigDraftProvider draft) {
    final quantity =
        double.tryParse(draft.yieldInputs[product.id]?.trim() ?? '') ?? 0;
    if (!product.isPieceBased) return quantity;
    final average =
        double.tryParse(_averageController(product).text.trim()) ?? 0;
    if (!average.isFinite || average <= 0) return 0;
    return PricingService.weightInKg(
      quantity: quantity,
      sellUnit: product.sellUnit,
      avgKgPerPiece: average,
    );
  }

  List<Product> _weighedProducts(
    List<Product> products,
    LivePigDraftProvider draft,
  ) => products.where((product) {
    final weight = double.tryParse(draft.yieldInputs[product.id]?.trim() ?? '');
    return weight != null && weight.isFinite && weight > 0;
  }).toList();

  int _priceFor(Product product, LivePigDraftProvider draft) =>
      draft.notForSale[product.id] == true
      ? 0
      : LivePigDraftProvider.parseCentavos(
              draft.priceInputs[product.id] ?? _controller(product, draft).text,
            ) ??
            -1;

  int _expectedSales(List<Product> products, LivePigDraftProvider draft) {
    final parts = products.map((product) {
      final price = _priceFor(product, draft);
      return BatchPricePart(
        productId: product.id,
        weightKg: _weightKgFor(product, draft),
        pricePerKgCentavos: price < 0 ? 0 : price,
      );
    }).toList();
    return PricingService.expectedSalesCentavos(parts);
  }

  void _open(Product product) {
    setState(() => _expandedProductId = product.id);
  }

  void _done(Product product, LivePigDraftProvider draft) {
    final text = _controller(product, draft).text.trim();
    final parsed = LivePigDraftProvider.parseCentavos(text);
    if (draft.notForSale[product.id] != true &&
        (parsed == null || parsed < 0)) {
      setState(() => _errors[product.id] = 'Set a price');
      return;
    }
    setState(() {
      _errors.remove(product.id);
      draft.setPrice(product.id, text);
      final remaining = _weighedProducts(_products, draft).where(
        (item) =>
            _priceFor(item, draft) < 0 ||
            (_controller(item, draft).text.trim().isEmpty &&
                draft.notForSale[item.id] != true),
      );
      _expandedProductId = remaining.isEmpty ? null : remaining.first.id;
    });
  }

  Future<void> _save(LivePigDraftProvider draft) async {
    final weighed = _weighedProducts(_products, draft);
    if (weighed.isEmpty) {
      _showMessage('Enter meat yields before setting prices.');
      return;
    }
    final fractionalPieceYields = weighed.where((product) {
      if (!product.isPieceBased) return false;
      final quantity =
          double.tryParse(draft.yieldInputs[product.id]?.trim() ?? '') ?? 0;
      return quantity % 1 != 0;
    }).toList();
    if (fractionalPieceYields.isNotEmpty) {
      _showMessage(
        'Enter whole pieces for: ${fractionalPieceYields.map((product) => product.name).join(', ')}',
      );
      return;
    }
    final missing = weighed
        .where(
          (product) =>
              draft.notForSale[product.id] != true &&
              _priceFor(product, draft) < 0,
        )
        .toList();
    if (missing.isNotEmpty) {
      setState(() {
        _expandedProductId = missing.first.id;
        for (final product in missing) {
          _errors[product.id] = 'Set a price';
        }
      });
      final key = _cardKeys[missing.first.id];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (key?.currentContext != null) {
          Scrollable.ensureVisible(
            key!.currentContext!,
            duration: const Duration(milliseconds: 250),
            alignment: 0.15,
          );
        }
      });
      _showMessage(
        'Set a price for: ${missing.map((product) => product.name).join(', ')}',
      );
      return;
    }
    final missingAverage = weighed.where((product) {
      if (!product.isPieceBased) return false;
      final average = double.tryParse(_averageController(product).text.trim());
      return average == null || !average.isFinite || average <= 0;
    }).toList();
    if (missingAverage.isNotEmpty) {
      setState(() => _expandedProductId = missingAverage.first.id);
      _showMessage(
        'Enter an average weight per piece for: ${missingAverage.map((product) => product.name).join(', ')}',
      );
      return;
    }

    final purchaseCost =
        LivePigDraftProvider.parseCentavos(draft.purchaseCostInput) ?? 0;
    final fees =
        LivePigDraftProvider.parseCentavos(draft.slaughterFeesInput) ?? 0;
    final totalCost = purchaseCost + fees;
    final expectedSales = _expectedSales(weighed, draft);
    final expectedGain = expectedSales - totalCost;

    final zeroPrice = weighed.where(
      (product) =>
          draft.notForSale[product.id] == true ||
          _priceFor(product, draft) == 0,
    );
    if (zeroPrice.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Not for sale'),
          content: Text(
            '${zeroPrice.map((product) => product.name).join(', ')} will be saved as Not for sale.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      if (!mounted) return;
    }

    if (expectedGain < 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Negative expected gain'),
          content: Text(
            'At these prices this batch loses ${formatPeso(-expectedGain)}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save anyway'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      if (!mounted) return;
    }

    final parts = weighed.map((product) {
      final price = _priceFor(product, draft);
      return BatchPricePart(
        productId: product.id,
        weightKg: _weightKgFor(product, draft),
        pricePerKgCentavos: price < 0 ? 0 : price,
      );
    }).toList();
    final allocations = PricingService.allocateLivePigCosts(
      totalBatchCostCentavos: totalCost,
      parts: parts,
    );
    final entries = <StockReceiptEntry>[
      for (var index = 0; index < weighed.length; index++)
        StockReceiptEntry(
          productId: weighed[index].id,
          quantity:
              double.tryParse(
                draft.yieldInputs[weighed[index].id]?.trim() ?? '',
              ) ??
              0,
          costCentavos: allocations[index],
          unit: weighed[index].sellUnit,
          pricePerKgCentavos: parts[index].pricePerKgCentavos,
          avgKgPerPiece: weighed[index].isPieceBased
              ? double.parse(_averageController(weighed[index]).text.trim())
              : null,
          costBasisPerKgCentavos: parts[index].weightKg > 0
              ? (allocations[index] / parts[index].weightKg).round()
              : 0,
        ),
    ];

    setState(() => _saving = true);
    draft.savePending(onError: _showWriteError);
    try {
      await context.read<InventoryService>().receiveLivePigYieldEntries(
        entries: entries,
        slaughterBatchId: draft.batchCode,
        completeRegistrationId: draft.registrationId,
        completionFields: {
          'slaughterDate': Timestamp.fromDate(draft.slaughterDate),
          'feesCentavos': fees,
          'totalBatchCostCentavos': totalCost,
          'totalYieldKg': parts.fold<double>(
            0,
            (total, part) => total + part.weightKg,
          ),
          'yieldPercent': draft.liveWeightInput.isEmpty
              ? 0
              : parts.fold<double>(0, (total, part) => total + part.weightKg) /
                    (double.tryParse(draft.liveWeightInput) ?? 1) *
                    100,
          'expectedSalesValueCentavos': expectedSales,
          'expectedGainCentavos': expectedGain,
          'priceSnapshot': {
            for (var index = 0; index < parts.length; index++)
              parts[index].productId: parts[index].pricePerKgCentavos,
          },
        },
      );
      draft.markCompleted();
      if (!mounted) return;
      Navigator.popUntil(context, (route) => route.isFirst);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Batch saved to inventory.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showWriteError(Object error) {
    _showMessage('Could not sync pending batch: $error');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final draft = context.watch<LivePigDraftProvider>();
    return PopScope<Object?>(
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return;
        draft.setCurrentStep(3);
        draft.savePending(onError: _showWriteError);
      },
      child: Scaffold(
        appBar: const KarniAppBar(title: 'Set Prices'),
        body: SafeArea(
          child: StreamBuilder<List<Product>>(
            stream: _productsStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text('Could not load catalog: ${snapshot.error}'),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              _products = _weighedProducts(snapshot.data!, draft);
              final expectedSales = _expectedSales(_products, draft);
              final purchaseCost =
                  LivePigDraftProvider.parseCentavos(draft.purchaseCostInput) ??
                  0;
              final fees =
                  LivePigDraftProvider.parseCentavos(
                    draft.slaughterFeesInput,
                  ) ??
                  0;
              final totalCost = purchaseCost + fees;
              final expectedGain = expectedSales - totalCost;
              return Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                      children: [
                        SectionCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Batch ${draft.batchCode}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 16,
                                    ),
                                  ),
                                  const StatusPill('Pending'),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Total Batch Cost: ${formatPeso(totalCost)}',
                              ),
                              Text(
                                'Purchase ${formatPeso(purchaseCost)} + Fees ${formatPeso(fees)}',
                              ),
                              Text(
                                'Total Yield: ${_totalYield(_products, draft).toStringAsFixed(2)} kg',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        for (final product in _products)
                          Padding(
                            key: _cardKeys.putIfAbsent(
                              product.id,
                              GlobalKey.new,
                            ),
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _PriceCard(
                              product: product,
                              weightKg: _weightKgFor(product, draft),
                              averageController: product.isPieceBased
                                  ? _averageController(product)
                                  : null,
                              onAverageChanged: (_) => setState(() {}),
                              draft: draft,
                              expanded: _expandedProductId == product.id,
                              controller: _controller(product, draft),
                              errorText: _errors[product.id],
                              onOpen: () => _open(product),
                              onDone: () => _done(product, draft),
                              onChanged: (value) {
                                draft.setPrice(product.id, value);
                                setState(() => _errors.remove(product.id));
                              },
                              onNotForSale: (value) {
                                if (value) {
                                  _previousPrices[product.id] = _controller(
                                    product,
                                    draft,
                                  ).text;
                                  draft.setNotForSale(product.id, true);
                                  _controller(product, draft).text = '0.00';
                                } else {
                                  draft.setNotForSale(product.id, false);
                                  _controller(product, draft).text =
                                      _previousPrices[product.id] ?? '';
                                  draft.setPrice(
                                    product.id,
                                    _controller(product, draft).text,
                                  );
                                }
                                setState(() {});
                              },
                            ),
                          ),
                        ExpectedSalesCard(
                          expectedSalesCentavos: expectedSales,
                          totalBatchCostCentavos: totalCost,
                          expectedGainCentavos: expectedGain,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: ElevatedButton(
                          onPressed: _saving ? null : () => _save(draft),
                          child: _saving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Save to Inventory'),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  double _totalYield(List<Product> products, LivePigDraftProvider draft) =>
      products.fold(
        0,
        (total, product) => total + _weightKgFor(product, draft),
      );
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({
    required this.product,
    required this.weightKg,
    required this.averageController,
    required this.onAverageChanged,
    required this.draft,
    required this.expanded,
    required this.controller,
    required this.errorText,
    required this.onOpen,
    required this.onDone,
    required this.onChanged,
    required this.onNotForSale,
  });

  final Product product;
  final double weightKg;
  final TextEditingController? averageController;
  final ValueChanged<String> onAverageChanged;
  final LivePigDraftProvider draft;
  final bool expanded;
  final TextEditingController controller;
  final String? errorText;
  final VoidCallback onOpen;
  final VoidCallback onDone;
  final ValueChanged<String> onChanged;
  final ValueChanged<bool> onNotForSale;

  @override
  Widget build(BuildContext context) {
    final notForSale = draft.notForSale[product.id] == true;
    final price = LivePigDraftProvider.parseCentavos(
      draft.priceInputs[product.id] ?? controller.text,
    );
    final expected = price == null ? null : (weightKg * price).round();
    return Semantics(
      label:
          '${product.name}, ${weightKg.toStringAsFixed(1)} kilograms, price ${price == null ? 0 : price / 100} pesos per kilogram. Double tap to edit price',
      button: true,
      child: SectionCard(
        child: Column(
          children: [
            InkWell(
              onTap: onOpen,
              child: Row(
                children: [
                  ProductPhoto(
                    photoUrl: product.photoUrl,
                    name: product.name,
                    size: 40,
                    radius: 10,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${product.name} · ${weightKg.toStringAsFixed(1)} kg',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          notForSale
                              ? 'Not for sale'
                              : price == null
                              ? 'No price yet'
                              : '${formatPeso(price)}/kg',
                          style: TextStyle(
                            color: notForSale
                                ? AppColors.textMuted
                                : price == null
                                ? AppColors.warning
                                : AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        expected == null ? 'Not priced' : formatPeso(expected),
                      ),
                      TextButton(
                        onPressed: onOpen,
                        child: Text(price == null ? 'Set price' : 'Edit price'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: expanded
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppTextField(
                            label: 'Selling Price per kg',
                            controller: controller,
                            enabled: !notForSale,
                            prefixText: '₱ ',
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [DecimalTextInputFormatter()],
                            errorText: errorText,
                            autofocus: true,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => onDone(),
                            onChanged: onChanged,
                          ),
                          if (averageController != null) ...[
                            const SizedBox(height: 10),
                            AppTextField(
                              label: 'Average weight per piece (kg)',
                              controller: averageController!,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: [DecimalTextInputFormatter()],
                              onChanged: onAverageChanged,
                            ),
                          ],
                          if (product.lastPricePerKgCentavos != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: ActionChip(
                                label: Text(
                                  '${formatPeso(product.lastPricePerKgCentavos!)} · Recent price',
                                ),
                                onPressed: () {
                                  final value =
                                      LivePigDraftProvider.centavosToInput(
                                        product.lastPricePerKgCentavos!,
                                      );
                                  controller.text = value;
                                  onChanged(value);
                                },
                              ),
                            ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Expanded(child: Text('Not for sale')),
                              Switch(
                                value: notForSale,
                                onChanged: onNotForSale,
                              ),
                            ],
                          ),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton(
                              onPressed: onDone,
                              child: const Text('Done'),
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
