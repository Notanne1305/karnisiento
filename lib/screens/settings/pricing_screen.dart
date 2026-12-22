import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/add_product_dialog.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class PricingScreen extends StatefulWidget {
  const PricingScreen({super.key});

  @override
  State<PricingScreen> createState() => _PricingScreenState();
}

class _PricingScreenState extends State<PricingScreen> {
  final Map<String, TextEditingController> _controllers = {};
  bool _saving = false;
  late final Stream<List<Product>> _productsStream;

  @override
  void initState() {
    super.initState();
    _productsStream = context.read<InventoryService>().watchActiveProducts();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(Product product) =>
      _controllers.putIfAbsent(
        product.id,
        () => TextEditingController(
          text: (product.pricePerKgCentavos / 100).toStringAsFixed(2),
        ),
      );

  Future<void> _savePrices(List<Product> products) async {
    final prices = <String, int>{};
    for (final product in products) {
      final parsed = double.tryParse(_controllerFor(product).text.trim());
      if (parsed == null || !parsed.isFinite || parsed < 0) {
        _showMessage('Enter a valid non-negative price for ${product.name}.');
        return;
      }
      prices[product.id] = (parsed * 100).round();
    }

    final service = context.read<InventoryService>();
    setState(() => _saving = true);
    try {
      await service.updateProductPrices(prices);
      _showMessage('Product prices saved.');
    } on FirebaseException catch (error) {
      _showMessage('Could not save prices: ${error.message ?? error.code}');
    } on StateError catch (error) {
      _showMessage(error.message);
    } finally {
      if (context.mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addProduct() async {
    await AddProductDialog.show(context);
  }

  void _showMessage(String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const KarniAppBar(title: 'Product Pricing'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _saving ? null : _addProduct,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Product'),
      ),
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
            return ListView(
              padding: const EdgeInsets.all(14),
              children: [
                const Text(
                  'Past transactions keep their saved unit price. Editing a catalog price only affects future sales.',
                  style: TextStyle(color: AppColors.textMuted, height: 1.4),
                ),
                const SizedBox(height: 10),
                if (products.isEmpty)
                  const SectionCard(
                    child: Text(
                      'No active catalog products. Add a product to get started.',
                    ),
                  ),
                ...products.map(
                  (product) => Padding(
                    key: ValueKey(product.id),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SectionCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  product.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Cost price: ${formatPeso(product.costCentavos)} / ${product.sellUnit}',
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 140,
                            child: TextField(
                              controller: _controllerFor(product),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: InputDecoration(
                                prefixText: '₱ ',
                                labelText: 'Selling price per kg',
                                suffixText: '/ kg',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (products.isNotEmpty)
                  ElevatedButton(
                    onPressed: _saving ? null : () => _savePrices(products),
                    child: _saving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save Prices'),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
