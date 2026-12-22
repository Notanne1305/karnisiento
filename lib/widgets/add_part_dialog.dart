import 'package:flutter/material.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/utils/app_colors.dart';

class AddPartDialog extends StatefulWidget {
  const AddPartDialog({super.key, required this.products});

  final List<Product> products;

  static Future<Map<String, dynamic>?> show(BuildContext context, {required List<Product> products}) =>
      showDialog<Map<String, dynamic>?>(
        context: context,
        builder: (_) => AddPartDialog(products: products),
      );

  @override
  State<AddPartDialog> createState() => _AddPartDialogState();
}

class _AddPartDialogState extends State<AddPartDialog> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController(text: '0');
  String? _selectedProductId;
  List<Product> get _products => widget.products;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _quantityController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedProductId == null) {
      setState(() => _errorMessage = 'Select a product.');
      return;
    }
    final quantity = double.tryParse(_quantityController.text.trim());
    if (quantity == null || quantity <= 0) {
      setState(() => _errorMessage = 'Enter a valid quantity greater than 0.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      if (!mounted) return;
      Navigator.of(context).pop({'productId': _selectedProductId, 'quantityKg': quantity});
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString());
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: AppColors.background,
      surfaceTintColor: AppColors.background,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 440,
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Add Part',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: AppColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_errorMessage != null) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      DropdownButtonFormField<String>(
                        decoration:
                            const InputDecoration(labelText: 'Product'),
                        initialValue: _selectedProductId,
                        items: _products.map((product) => DropdownMenuItem(
                          value: product.id,
                          child: Text(product.name),
                        )).toList(),
                        onChanged: (value) {
                          setState(() => _selectedProductId = value);
                        },
                      ),
                      const SizedBox(height: 10),
                      // Quantity
                      TextFormField(
                        controller: _quantityController,
                        decoration: const InputDecoration(
                          labelText: 'Quantity (kg)',
                          hintText: 'e.g. 2.5',
                        ),
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        validator: (value) => value != null && value.trim().isNotEmpty
                            ? null
                            : 'Enter a quantity',
                        onChanged: (value) {
                          setState(() => _errorMessage = null);
                        },
                      ),
                      const SizedBox(height: 10),
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: _isLoading ? null : _save,
                    child: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Add'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}