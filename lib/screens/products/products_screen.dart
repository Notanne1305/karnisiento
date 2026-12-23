import 'package:flutter/material.dart';
import 'package:karnisiento/models/inventory_batch.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/screens/products/edit_product_dialog.dart';
import 'package:karnisiento/services/fifo_sale_pricing.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/add_product_dialog.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/typed_confirmation_dialog.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

enum _ProductAction { edit, archive, delete }

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  late final Stream<List<Product>> _active;
  late final Stream<List<InventoryBatch>> _batches;
  bool _busy = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final service = context.read<InventoryService>();
    _active = service.watchActiveProducts();
    _batches = service.watchActiveBatches();
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _add(List<Product> products) async {
    final id = await AddProductDialog.show(
      context,
      existingNames: products.map((product) => product.name).toSet(),
    );
    if (id != null) _message('Product added.');
  }

  Future<void> _action(
    _ProductAction action,
    Product product,
    List<Product> products,
  ) async {
    if (_busy) return;
    final service = context.read<InventoryService>();
    if (action == _ProductAction.edit) {
      final saved = await showDialog<bool>(
        context: context,
        builder: (_) => EditProductDialog(
          product: product,
          existingNames: products
              .where((item) => item.id != product.id)
              .map((item) => item.name)
              .toSet(),
        ),
      );
      if (saved == true) _message('Product updated.');
      return;
    }
    final deleting = action == _ProductAction.delete;
    final confirmed = await TypedConfirmationDialog.show(
      context,
      title: deleting ? 'Permanently delete product?' : 'Archive product?',
      message: deleting
          ? 'Products linked to stock or sales cannot be deleted. Type the product name or ID to confirm.'
          : 'The product can be restored later. Type the product name or ID to confirm.',
      confirmLabel: deleting ? 'Delete permanently' : 'Archive',
      acceptedValues: [product.name, product.id],
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      switch (action) {
        case _ProductAction.archive:
          await service.archiveProduct(product.id);
          _message('Product archived.');
        case _ProductAction.delete:
          await service.deleteProduct(product.id);
          _message('Product deleted.');
        case _ProductAction.edit:
          break;
      }
    } catch (error) {
      _message(
        error is StateError
            ? error.message
            : 'Could not update product. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Product>>(
    stream: _active,
    builder: (context, activeSnapshot) => StreamBuilder<List<InventoryBatch>>(
      stream: _batches,
      builder: (context, batchSnapshot) => Scaffold(
        appBar: const KarniAppBar(title: 'Products'),
        floatingActionButton: AddFab(
          tooltip: 'Add product',
          heroTag: 'products-add-fab',
          onPressed: activeSnapshot.hasData && !_busy
              ? () => _add(activeSnapshot.data!)
              : null,
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search products',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                ),
              ),
              Expanded(
                child: _productList(
                  activeSnapshot,
                  batchSnapshot.data ?? const <InventoryBatch>[],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _productList(
    AsyncSnapshot<List<Product>> snapshot,
    List<InventoryBatch> batches,
  ) {
    if (snapshot.hasError) {
      return const Center(child: Text('Could not load products.'));
    }
    if (!snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }
    final products = List<Product>.of(snapshot.data!)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final filtered = products
        .where((product) => product.name.toLowerCase().contains(_query))
        .toList();
    if (filtered.isEmpty) {
      return Center(
        child: Text(
          _query.isNotEmpty
              ? 'No matching products.'
              : 'No products yet. Add a product to get started.',
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final product = filtered[index];
        return SectionCard(
          padding: 0,
          child: ListTile(
            minVerticalPadding: 14,
            leading: ProductPhoto(
              photoUrl: product.photoUrl,
              name: product.name,
              size: 48,
            ),
            title: Text(
              product.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '₱${(fifoCurrentPrice(product, batches) / 100).toStringAsFixed(2)} per kg · Sold by ${product.isPieceBased ? 'piece' : 'kg'}',
              style: const TextStyle(color: AppColors.textMuted),
            ),
            trailing: PopupMenuButton<_ProductAction>(
              tooltip: 'Product actions',
              enabled: !_busy,
              onSelected: (action) => _action(action, product, products),
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: _ProductAction.edit,
                  child: Text('Edit'),
                ),
                const PopupMenuItem(
                  value: _ProductAction.archive,
                  child: Text('Archive'),
                ),
                const PopupMenuItem(
                  value: _ProductAction.delete,
                  child: Text('Delete permanently'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
