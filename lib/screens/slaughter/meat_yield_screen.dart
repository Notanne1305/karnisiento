import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/services/live_pig_draft_provider.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/widgets/add_product_dialog.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class MeatYieldScreen extends StatefulWidget {
  const MeatYieldScreen({super.key});

  @override
  State<MeatYieldScreen> createState() => _MeatYieldScreenState();
}

class _MeatYieldScreenState extends State<MeatYieldScreen> {
  final Map<String, TextEditingController> _yieldControllers = {};
  final Map<String, TextEditingController> _pieceControllers = {};
  final Map<String, GlobalKey> _yieldKeys = {};
  final Map<String, String> _yieldErrors = {};
  late final Stream<List<Product>> _productsStream;
  String? _yieldSummaryError;
  List<Product> _loadedProducts = const [];
  List<Product> _catalogProducts = const [];

  @override
  void initState() {
    super.initState();
    final service = context.read<InventoryService>();
    final draft = context.read<LivePigDraftProvider>();
    _productsStream = service.watchActiveProducts();
    draft.setCurrentStep(3);
    final purchaseCostCentavos =
        LivePigDraftProvider.parseCentavos(draft.purchaseCostInput) ?? 0;
    final feesCentavos =
        LivePigDraftProvider.parseCentavos(draft.slaughterFeesInput) ?? 0;
    if (draft.totalBatchCostInput.isEmpty) {
      draft.setTotalBatchCost(
        LivePigDraftProvider.centavosToInput(
          purchaseCostCentavos + feesCentavos,
        ),
      );
    }
    for (final entry in draft.yieldInputs.entries) {
      _yieldControllers[entry.key] = TextEditingController(text: entry.value);
    }
  }

  @override
  void dispose() {
    for (final controller in _yieldControllers.values) {
      controller.dispose();
    }
    for (final controller in _pieceControllers.values) { controller.dispose(); }
    super.dispose();
  }

  TextEditingController _yieldController(
    LivePigDraftProvider draft,
    Product product,
  ) => _yieldControllers.putIfAbsent(
    product.id,
    () => TextEditingController(text: draft.yieldInputs[product.id] ?? ''),
  );

  TextEditingController _pieceController(LivePigDraftProvider draft, Product product, int index) {
    final key = '${product.id}:$index';
    return _pieceControllers.putIfAbsent(key, () => TextEditingController(
      text: (draft.pieceWeightInputs[product.id] ?? const <String>[]).length > index
          ? draft.pieceWeightInputs[product.id]![index] : '',
    ));
  }

  void _toggleDefaultPart(
    Product product,
    bool selected,
    LivePigDraftProvider draft,
  ) {
    if (selected) {
      draft.setYield(product.id, '');
    } else {
      draft.removeYield(product.id);
      _yieldControllers.remove(product.id)?.dispose();
      _yieldKeys.remove(product.id);
      _yieldErrors.remove(product.id);
    }
    setState(() {});
  }

  void _selectAllParts(
    List<Product> products,
    LivePigDraftProvider draft,
  ) {
    draft.populateDefaultYieldParts(products.map((product) => product.id));
    setState(() {});
  }

  Future<void> _addPart(LivePigDraftProvider draft) async {
    final productId = await AddProductDialog.show(
      context,
      existingNames: _catalogProducts.map((product) => product.name).toSet(),
      customPart: true,
    );
    if (!mounted || productId == null) return;
    draft.setYield(productId, '');

  }

  void _deletePart(LivePigDraftProvider draft, Product product) {
    draft.removeYield(product.id);
    _yieldControllers.remove(product.id)?.dispose();
    _yieldKeys.remove(product.id);
  }

  bool _validate(List<Product> products, LivePigDraftProvider draft) {
    _yieldErrors.clear();
    var totalYield = 0.0;
    for (final product in products) {
      final input = draft.yieldInputs[product.id]?.trim() ?? '';
      if (input.isEmpty) continue;
      final quantity = double.tryParse(input);
      if (quantity == null || !quantity.isFinite || quantity < 0) {
        _yieldErrors[product.id] = 'Enter a valid yield.';
      } else {
        if (product.isPieceBased && quantity > 0) {
          final weights = draft.pieceWeightInputs[product.id] ?? const <String>[];
          if (weights.length != quantity || weights.any((value) {
            final weight = double.tryParse(value.trim());
            return weight == null || !weight.isFinite || weight <= 0;
          })) {
            _yieldErrors[product.id] = 'Enter a valid weight for every piece.';
          }
        }
        totalYield += quantity;
      }
    }
    _yieldSummaryError = totalYield <= 0
        ? 'Enter a measured yield for at least one product.'
        : null;
    setState(() {});

    final firstInvalidId = _yieldErrors.keys.firstOrNull;
    final invalidKey = firstInvalidId == null
        ? _yieldSummaryError == null || products.isEmpty
              ? null
              : _yieldKeys[products.first.id]
        : _yieldKeys[firstInvalidId];
    final target = invalidKey?.currentContext;
    if (target != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (target.mounted) {
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 250),
            alignment: 0.2,
          );
        }
      });
    }
    return _yieldErrors.isEmpty && _yieldSummaryError == null;
  }

  void _continue(List<Product> products, LivePigDraftProvider draft) {
    if (products.isEmpty) {
      _showMessage('Add catalog products before recording meat yield.');
      return;
    }
    if (!_validate(products, draft)) return;

    draft.setCurrentStep(4);
    draft.savePending(onError: _showWriteError);
    Navigator.pushNamed(context, AppRoutes.setPrices);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _showWriteError(Object error) {
    _showMessage('Could not sync pending batch: $error');
  }

  void _handlePop(LivePigDraftProvider draft, bool didPop) {
    if (!didPop) return;
    final messenger = ScaffoldMessenger.of(context);
    draft.setCurrentStep(2);
    if (draft.savePending(
      onError: (error) => messenger.showSnackBar(
        SnackBar(content: Text('Could not sync pending batch: $error')),
      ),
    )) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        messenger.showSnackBar(
          SnackBar(content: Text('Saved as pending: ${draft.batchCode}')),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = context.watch<LivePigDraftProvider>();

    return PopScope<Object?>(
      onPopInvokedWithResult: (didPop, _) => _handlePop(draft, didPop),
      child: Scaffold(
        appBar: const KarniAppBar(title: 'Meat Yield'),
        body: SafeArea(
          child: StreamBuilder<List<Product>>(
            stream: _productsStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Could not load catalog: ${snapshot.error}'),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final products = snapshot.data!;
              _catalogProducts = products;
              _loadedProducts = products;
              if (products.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('No active products available.'),
                      ],
                    ),
                  ),
                );
              }
              final selectedProducts = products
                  .where((product) => draft.yieldInputs.containsKey(product.id))
                  .toList();
              _loadedProducts = selectedProducts;
              final totalYield = products.fold<double>(
                0,
                (total, product) {
                  if (!draft.yieldInputs.containsKey(product.id)) return total;
                  if (product.isPieceBased) {
                    return total + (draft.pieceWeightInputs[product.id] ?? const <String>[])
                        .fold<double>(0, (sum, value) => sum + (double.tryParse(value.trim()) ?? 0));
                  }
                  return total + (double.tryParse(draft.yieldInputs[product.id]?.trim() ?? '') ?? 0);
                },
              );
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _StepHeader(),
                    const SizedBox(height: 14),
                    SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _addPart(draft),
                            icon: const Icon(Icons.add),
                            label: const Text('Add part'),
                          ),
                          const SizedBox(height: 12),
                              Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Populate parts',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    _selectAllParts(products, draft),
                                child: const Text('Select All'),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: products.map((product) {
                              final selected = draft.yieldInputs.containsKey(
                                product.id,
                              );
                              return ChoiceChip(
                                showCheckmark: false,
                                avatar: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: ProductPhoto(
                                    photoUrl: product.photoUrl,
                                    name: product.name,
                                    size: 24,
                                    radius: 12,
                                  ),
                                ),
                                label: Text(product.name),
                                selected: selected,
                                selectedColor: AppColors.primary,
                                labelStyle: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : AppColors.primary,
                                ),
                                onSelected: (value) =>
                                    _toggleDefaultPart(product, value, draft),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final product in selectedProducts)
                      Padding(
                        key: _yieldKeys.putIfAbsent(product.id, GlobalKey.new),
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SectionCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                            children: [
                              ProductPhoto(
                                photoUrl: product.photoUrl,
                                name: product.name,
                                size: 40,
                                radius: 10,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  product.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 116,
                                child: AppTextField(
                                  label: 'Yield (${product.sellUnit})',
                                  controller: _yieldController(draft, product),
                                  keyboardType: TextInputType.numberWithOptions(
                                    decimal: !product.isPieceBased,
                                  ),
                                  inputFormatters: [
                                    if (product.isPieceBased)
                                      FilteringTextInputFormatter.digitsOnly
                                    else
                                      DecimalTextInputFormatter(),
                                  ],
                                  errorText: _yieldErrors[product.id],
                                  onChanged: (value) {
                                    draft.setYield(product.id, value);
                                    if (_yieldErrors.containsKey(product.id) ||
                                        _yieldSummaryError != null) {
                                      setState(() {
                                        _yieldErrors.remove(product.id);
                                        _yieldSummaryError = null;
                                      });
                                    }
                                  },
                                ),
                              ),
                              IconButton(
                                tooltip: 'Delete ${product.name}',
                                onPressed: () => _deletePart(draft, product),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                              ),
                              if (product.isPieceBased) ...[
                                const SizedBox(height: 12),
                                for (var index = 0;
                                    index < (int.tryParse(draft.yieldInputs[product.id]?.trim() ?? '') ?? 0);
                                    index++)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: AppTextField(
                                      label: '${product.name} ${index + 1} weight (kg)',
                                      controller: _pieceController(draft, product, index),
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      inputFormatters: [DecimalTextInputFormatter()],
                                      errorText: _yieldErrors[product.id],
                                      onChanged: (value) => draft.setPieceWeight(product.id, index, value),
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    if (_yieldSummaryError != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 12, bottom: 8),
                        child: Text(
                          _yieldSummaryError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    SectionCard(
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Total Yield',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                '${totalYield.toStringAsFixed(2)} kg',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ElevatedButton(
              onPressed: () => _continue(_loadedProducts, draft),
              child: const Text('Save & Continue'),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Step 3: Meat yield',
          style: TextStyle(
            color: AppColors.textMuted,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: List.generate(
            4,
            (index) => Expanded(
              child: Container(
                height: 4,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
