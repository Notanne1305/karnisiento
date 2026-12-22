import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/models/supplier.dart';
import 'package:karnisiento/services/cloudinary_service.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/default_parts.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/expected_sales_card.dart';
import 'package:karnisiento/widgets/add_product_dialog.dart';
import 'package:karnisiento/widgets/add_supplier_dialog.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class ButcheredMeatScreen extends StatefulWidget {
  const ButcheredMeatScreen({super.key, this.initialSupplierId});
  final String? initialSupplierId;

  @override
  State<ButcheredMeatScreen> createState() => _ButcheredMeatScreenState();
}

class _ButcheredMeatScreenState extends State<ButcheredMeatScreen> {
  static const _addSupplierOption = '__add_new_supplier__';

  final _quantityControllers = <String, TextEditingController>{};
  final _costControllers = <String, TextEditingController>{};
  final _avgKgPerPieceControllers = <String, TextEditingController>{};
  final _selectedProductIds = <String>{};
  DateTime _deliveryDate = DateUtils.dateOnly(DateTime.now());
  String? _supplierId;
  bool _saving = false;
  bool _isUploadingPhoto = false;
  XFile? _photoFile;
  Uint8List? _photoBytes;
  String? _photoUrl;
  String? _photoUploadError;
  int _supplierDropdownRevision = 0;
  int _step = 1;
  List<Product> _visibleProducts = const [];
  List<Supplier> _visibleSuppliers = const [];
  String? _expandedPriceId;
  final _priceControllers = <String, TextEditingController>{};
  late final Stream<List<Product>> _productsStream;
  late final Stream<List<Supplier>> _suppliersStream;

  @override
  void initState() {
    super.initState();
    _supplierId = widget.initialSupplierId;
    final service = context.read<InventoryService>();
    _productsStream = service.watchActiveProducts();
    _loadDefaultParts(service);
    _suppliersStream = service.watchSuppliers();
  }

  Future<void> _loadDefaultParts(InventoryService service) async {
    try {
      await service.ensureDefaultParts();
    } catch (error) {
      if (mounted) _showMessage('Could not load default parts: $error');
    }
  }

  @override
  void dispose() {
    for (final controller in [
      ..._quantityControllers.values,
      ..._costControllers.values,
      ..._priceControllers.values,
      ..._avgKgPerPieceControllers.values,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _quantityController(Product product) =>
      _quantityControllers.putIfAbsent(product.id, TextEditingController.new);

  TextEditingController _costController(Product product) =>
      _costControllers.putIfAbsent(product.id, TextEditingController.new);

  TextEditingController _avgKgPerPieceController(Product product) =>
      _avgKgPerPieceControllers.putIfAbsent(
        product.id,
        () => TextEditingController(
          text: product.avgKgPerPiece?.toString() ?? '',
        ),
      );

  TextEditingController _priceController(Product product) =>
      _priceControllers.putIfAbsent(
        product.id,
        () => TextEditingController(
          text: product.pricePerKgCentavos > 0
              ? (product.pricePerKgCentavos / 100).toStringAsFixed(2)
              : '',
        ),
      );

  double _weightKg(Product product) {
    final quantity = double.tryParse(_quantityController(product).text) ?? 0;
    return product.isPieceBased
        ? quantity *
              (double.tryParse(_avgKgPerPieceController(product).text) ?? 0)
        : quantity;
  }

  int _priceCentavos(Product product) =>
      ((double.tryParse(_priceController(product).text) ?? 0) * 100).round();

  int _batchCost(List<Product> products) => products.fold<int>(0, (
    total,
    product,
  ) {
    final quantity = double.tryParse(_quantityController(product).text) ?? 0;
    final cost = double.tryParse(_costController(product).text) ?? 0;
    return total + (quantity * cost * 100).round();
  });

  int _expectedSales(List<Product> products) =>
      products.fold<int>(0, (total, product) {
        return total + (_weightKg(product) * _priceCentavos(product)).round();
      });

  Future<void> _save(List<Product> products, List<Supplier> suppliers) async {
    final supplierId = suppliers.any((supplier) => supplier.id == _supplierId)
        ? _supplierId
        : suppliers.isEmpty
        ? null
        : suppliers.first.id;
    final selectedProducts = products
        .where((product) => _selectedProductIds.contains(product.id))
        .toList();
    if (supplierId == null || selectedProducts.isEmpty) {
      _showMessage('Select a supplier and at least one product.');
      return;
    }

    Supplier? supplier;
    for (final item in suppliers) {
      if (item.id == supplierId) {
        supplier = item;
        break;
      }
    }
    if (supplier == null) {
      _showMessage('Select an active supplier.');
      return;
    }

    final entries = <StockReceiptEntry>[];
    for (final product in selectedProducts) {
      final quantity = double.tryParse(
        _quantityController(product).text.trim(),
      );
      final cost = double.tryParse(_costController(product).text.trim());
      final avgKgPerPiece = product.isPieceBased
          ? double.tryParse(_avgKgPerPieceController(product).text.trim())
          : null;
      if (quantity == null ||
          !quantity.isFinite ||
          quantity <= 0 ||
          cost == null ||
          !cost.isFinite ||
          cost < 0 ||
          (product.isPieceBased &&
              (avgKgPerPiece == null ||
                  !avgKgPerPiece.isFinite ||
                  avgKgPerPiece <= 0))) {
        _showMessage('Enter valid quantity and cost for ${product.name}.');
        return;
      }
      entries.add(
        StockReceiptEntry(
          productId: product.id,
          quantity: quantity,
          costCentavos: (cost * 100).round(),
          unit: product.sellUnit,
          avgKgPerPiece: avgKgPerPiece,
          supplierId: supplier.id,
          deliveryDate: _deliveryDate,
          pricePerKgCentavos: _priceCentavos(product),
          costBasisPerKgCentavos: product.isPieceBased
              ? (cost * 100 / avgKgPerPiece!).round()
              : (cost * 100).round(),
        ),
      );
    }
    if (_photoFile != null && _photoUrl == null) {
      _showMessage('Upload or remove the selected photo before saving.');
      return;
    }

    setState(() => _saving = true);
    try {
      final inventoryService = context.read<InventoryService>();
      final batchCode = await inventoryService.nextAlreadyButcheredBatchCode(
        _deliveryDate,
        fallbackCode: InventoryService.fallbackAlreadyButcheredBatchCode(
          _deliveryDate,
        ),
      );
      await inventoryService.receiveStockEntries(
        entries: entries,
        source: 'Supplier',
        reason: 'Supplier Delivery',
        referenceId: batchCode,
        stockBatchId: batchCode,
        photoUrl: _photoUrl,
      );
      if (!mounted) return;
      _showMessage('Supplier stock and movement log saved.');
      Navigator.pop(context);
    } on FirebaseException catch (error) {
      _showMessage(
        'Could not save supplier stock: ${error.message ?? error.code}',
      );
    } on StateError catch (error) {
      _showMessage(error.message);
    } on ArgumentError catch (error) {
      _showMessage(error.message?.toString() ?? 'The stock entry is invalid.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showPhotoOptions() async {
    final action = await showModalBottomSheet<_PhotoAction>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Add delivery photo',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Take a photo'),
                onTap: () => Navigator.pop(sheetContext, _PhotoAction.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(sheetContext, _PhotoAction.gallery),
              ),
              if (_photoFile != null || _photoUrl != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Remove photo'),
                  onTap: () => Navigator.pop(sheetContext, _PhotoAction.remove),
                ),
              ListTile(
                leading: const Icon(Icons.close),
                title: const Text('Cancel'),
                onTap: () => Navigator.pop(sheetContext, _PhotoAction.cancel),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || action == null || action == _PhotoAction.cancel) return;
    if (action == _PhotoAction.remove) {
      _removePhoto();
      return;
    }

    try {
      final image = await ImagePicker().pickImage(
        source: action == _PhotoAction.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (!mounted || image == null) return;
      setState(() {
        _photoFile = image;
        _photoBytes = null;
        _photoUrl = null;
        _photoUploadError = null;
      });
      await _uploadPhoto();
    } on PlatformException catch (error) {
      final denied =
          error.code.toLowerCase().contains('permission') ||
          error.code.toLowerCase().contains('denied');
      _showMessage(
        denied ? 'Photo permission denied.' : 'Could not select that photo.',
      );
    } on Exception {
      _showMessage('Could not select that photo.');
    }
  }

  Future<void> _uploadPhoto() async {
    final image = _photoFile;
    if (image == null || _isUploadingPhoto) return;
    setState(() {
      _isUploadingPhoto = true;
      _photoUploadError = null;
    });
    try {
      final bytes = await image.readAsBytes();
      if (!mounted || !identical(_photoFile, image)) return;
      setState(() => _photoBytes = bytes);
      final uploaded = await context
          .read<CloudinaryService>()
          .uploadInventoryPhoto(image);
      if (!mounted || !identical(_photoFile, image)) return;
      setState(() => _photoUrl = uploaded.url);
    } on StateError catch (error) {
      if (mounted && identical(_photoFile, image)) {
        setState(() => _photoUploadError = error.message);
      }
    } on Exception catch (error) {
      if (mounted && identical(_photoFile, image)) {
        setState(() => _photoUploadError = 'Could not upload photo: $error');
      }
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  void _removePhoto() {
    setState(() {
      _photoFile = null;
      _photoBytes = null;
      _photoUrl = null;
      _photoUploadError = null;
    });
  }

  Future<void> _selectDeliveryDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _deliveryDate,
      firstDate: DateTime(1900),
      lastDate: today,
    );
    if (selectedDate != null && mounted) {
      setState(() => _deliveryDate = DateUtils.dateOnly(selectedDate));
    }
  }

  Future<void> _addProduct() async {
    final productId = await AddProductDialog.show(context);
    if (mounted && productId != null) {
      setState(() => _selectedProductIds.add(productId));
    }
  }

  Future<void> _addSupplier() async {
    final supplierId = await AddSupplierDialog.show(context);
    if (mounted) {
      setState(() {
        _supplierDropdownRevision++;
        if (supplierId != null) _supplierId = supplierId;
      });
    }
  }

  void _savePrices() {
    final selected = _visibleProducts
        .where((p) => _selectedProductIds.contains(p.id))
        .toList();
    if (selected.isEmpty || _visibleSuppliers.isEmpty) {
      _showMessage('Select a supplier and at least one product.');
      return;
    }
    for (final product in selected) {
      final price = double.tryParse(_priceController(product).text.trim());
      if (price == null || !price.isFinite || price < 0) {
        setState(() => _expandedPriceId = product.id);
        _showMessage('Enter a valid selling price for ${product.name}.');
        return;
      }
    }
    _save(_visibleProducts, _visibleSuppliers);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: _step == 1 && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving && _step > 1) setState(() => _step--);
      },
      child: Scaffold(
        appBar: KarniAppBar(
          title: _step == 3 ? 'Set Prices' : 'Already Butchered',
        ),
        bottomNavigationBar: _step == 3
            ? SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ElevatedButton(
                    onPressed: _saving ? null : _savePrices,
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save to Inventory'),
                  ),
                ),
              )
            : null,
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
              final products = [...snapshot.data!]
                ..sort(
                  (a, b) =>
                      a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                );
              final selectedProducts = products
                  .where((product) => _selectedProductIds.contains(product.id))
                  .toList();
              return StreamBuilder<List<Supplier>>(
                stream: _suppliersStream,
                builder: (context, supplierSnapshot) {
                  if (supplierSnapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          'Could not load suppliers: ${supplierSnapshot.error}',
                        ),
                      ),
                    );
                  }
                  if (!supplierSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final suppliers = supplierSnapshot.data!;
                  _visibleProducts = products;
                  _visibleSuppliers = suppliers;
                  final selectedSupplierId =
                      suppliers.any((supplier) => supplier.id == _supplierId)
                      ? _supplierId
                      : suppliers.isEmpty
                      ? null
                      : suppliers.first.id;
                  return Column(
                    children: [
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 22),
                          children: [
                            _StockStepHeader(step: _step),
                            const SizedBox(height: 14),
                            if (_step == 1) ...[
                              DropdownButtonFormField<String>(
                                key: ValueKey(
                                  'supplier:$_supplierDropdownRevision:$selectedSupplierId',
                                ),
                                initialValue: selectedSupplierId,
                                decoration: const InputDecoration(
                                  labelText: 'Supplier',
                                ),
                                items: [
                                  ...suppliers.map(
                                    (supplier) => DropdownMenuItem(
                                      value: supplier.id,
                                      child: Text(supplier.name),
                                    ),
                                  ),
                                  const DropdownMenuItem(
                                    value: _addSupplierOption,
                                    child: Text('➕ Add New Supplier...'),
                                  ),
                                ],
                                onChanged: (value) {
                                  if (value == _addSupplierOption) {
                                    _addSupplier();
                                  } else {
                                    setState(() => _supplierId = value);
                                  }
                                },
                              ),
                              const SizedBox(height: 10),
                              InputDecorator(
                                decoration: InputDecoration(
                                  labelText: 'Delivery Date',
                                  suffixIcon: IconButton(
                                    tooltip: 'Choose delivery date',
                                    onPressed: _saving
                                        ? null
                                        : _selectDeliveryDate,
                                    icon: const Icon(
                                      Icons.calendar_month_outlined,
                                    ),
                                  ),
                                ),
                                child: InkWell(
                                  onTap: _saving ? null : _selectDeliveryDate,
                                  child: SizedBox(
                                    width: double.infinity,
                                    child: Text(
                                      MaterialLocalizations.of(context)
                                          .formatMediumDate(_deliveryDate),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              SectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Delivery photo (optional)',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    if (_photoBytes != null)
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: Image.memory(
                                          _photoBytes!,
                                          height: 180,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                        ),
                                      )
                                    else if (_photoUrl != null)
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: Image.network(
                                          _photoUrl!,
                                          height: 180,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) =>
                                              const Padding(
                                                padding: EdgeInsets.symmetric(
                                                  vertical: 14,
                                                ),
                                                child: Text(
                                                  'Previously uploaded photo is unavailable.',
                                                ),
                                              ),
                                        ),
                                      )
                                    else
                                      const Text(
                                        'Attach a photo of the delivery, if available.',
                                        style: TextStyle(
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    if (_isUploadingPhoto) ...[
                                      const SizedBox(height: 10),
                                      const LinearProgressIndicator(),
                                      const SizedBox(height: 6),
                                      const Text('Uploading photo...'),
                                    ],
                                    if (_photoUploadError != null) ...[
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              _photoUploadError!,
                                              style: const TextStyle(
                                                color: AppColors.debtFg,
                                              ),
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: _isUploadingPhoto
                                                ? null
                                                : _uploadPhoto,
                                            child: const Text('Retry'),
                                          ),
                                        ],
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    OutlinedButton.icon(
                                      onPressed: _isUploadingPhoto || _saving
                                          ? null
                                          : _showPhotoOptions,
                                      icon: const Icon(
                                        Icons.add_a_photo_outlined,
                                      ),
                                      label: Text(
                                        _photoFile == null && _photoUrl == null
                                            ? 'Upload Photo'
                                            : 'Replace Photo',
                                      ),
                                    ),
                                    if (_photoFile != null || _photoUrl != null)
                                      TextButton.icon(
                                        onPressed: _isUploadingPhoto || _saving
                                            ? null
                                            : _removePhoto,
                                        icon: const Icon(Icons.delete_outline),
                                        label: const Text('Remove'),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                            if (_step == 2) ...[
                              SectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton.icon(
                                        onPressed: _saving ? null : _addProduct,
                                        icon: const Icon(Icons.add),
                                        label: const Text('Add part'),
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      children: [
                                        const Expanded(
                                          child: Text(
                                            'Populate default parts',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () => setState(
                                            () => _selectedProductIds.addAll(
                                              products
                                                  .where(
                                                    (p) =>
                                                        DefaultParts.isDefaultName(
                                                          p.name,
                                                        ),
                                                  )
                                                  .map((p) => p.id),
                                            ),
                                          ),
                                          child: const Text('Select All'),
                                        ),
                                      ],
                                    ),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        for (final product in products)
                                          if (DefaultParts.isDefaultName(
                                                product.name,
                                              ) ||
                                              _selectedProductIds.contains(
                                                product.id,
                                              ))
                                            ChoiceChip(
                                              showCheckmark: false,
                                              avatar: ProductPhoto(
                                                photoUrl: product.photoUrl,
                                                name: product.name,
                                                size: 18,
                                                radius: 9,
                                              ),
                                              label: Text(product.name),
                                              selected: _selectedProductIds
                                                  .contains(product.id),
                                              selectedColor: AppColors.primary,
                                              labelStyle: TextStyle(
                                                color:
                                                    _selectedProductIds
                                                        .contains(product.id)
                                                    ? Colors.white
                                                    : AppColors.primary,
                                              ),
                                              onSelected: (selected) =>
                                                  setState(() {
                                                    if (selected) {
                                                      _selectedProductIds.add(
                                                        product.id,
                                                      );
                                                    } else {
                                                      _selectedProductIds
                                                          .remove(product.id);
                                                    }
                                                  }),
                                            ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              for (final product in selectedProducts)
                                Padding(
                                  key: ValueKey(
                                    'delivery-product:${product.id}',
                                  ),
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: SectionCard(
                                    child: Column(
                                      children: [
                                        Row(
                                          children: [
                                            ProductPhoto(
                                              photoUrl: product.photoUrl,
                                              name: product.name,
                                              size: 44,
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
                                            IconButton(
                                              tooltip: 'Remove ${product.name}',
                                              onPressed: _saving
                                                  ? null
                                                  : () => setState(
                                                      () => _selectedProductIds
                                                          .remove(product.id),
                                                    ),
                                              icon: const Icon(Icons.close),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: AppTextField(
                                                label:
                                                    'Quantity (${product.sellUnit})',
                                                controller: _quantityController(
                                                  product,
                                                ),
                                                keyboardType:
                                                    TextInputType.numberWithOptions(
                                                      decimal:
                                                          !product.isPieceBased,
                                                    ),
                                                inputFormatters: [
                                                  if (product.isPieceBased)
                                                    FilteringTextInputFormatter
                                                        .digitsOnly
                                                  else
                                                    DecimalTextInputFormatter(),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: AppTextField(
                                                label: product.isPieceBased
                                                    ? 'Cost per piece'
                                                    : 'Cost per kg',
                                                controller: _costController(
                                                  product,
                                                ),
                                                hint: '₱',
                                                keyboardType:
                                                    const TextInputType.numberWithOptions(
                                                      decimal: true,
                                                    ),
                                                inputFormatters: [
                                                  DecimalTextInputFormatter(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (product.isPieceBased) ...[
                                          const SizedBox(height: 10),
                                          AppTextField(
                                            label:
                                                'Average weight per piece (kg)',
                                            controller:
                                                _avgKgPerPieceController(
                                                  product,
                                                ),
                                            hint: 'e.g. 4.0',
                                            keyboardType:
                                                const TextInputType.numberWithOptions(
                                                  decimal: true,
                                                ),
                                            inputFormatters: [
                                              DecimalTextInputFormatter(),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                            if (_step == 3) ...[
                              SectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Already butchered delivery',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Total Batch Cost: ${formatPeso(_batchCost(selectedProducts))}',
                                    ),
                                    Text(
                                      'Total Yield: ${selectedProducts.fold<double>(0, (total, p) => total + _weightKg(p)).toStringAsFixed(2)} kg',
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              for (final product in selectedProducts)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _ButcheredPriceCard(
                                    product: product,
                                    weightKg: _weightKg(product),
                                    price: _priceController(product),
                                    expanded: _expandedPriceId == product.id,
                                    onToggle: () => setState(
                                      () => _expandedPriceId =
                                          _expandedPriceId == product.id
                                          ? null
                                          : product.id,
                                    ),
                                    onChanged: (_) => setState(() {}),
                                  ),
                                ),
                              ExpectedSalesCard(
                                expectedSalesCentavos: _expectedSales(
                                  selectedProducts,
                                ),
                                totalBatchCostCentavos: _batchCost(
                                  selectedProducts,
                                ),
                                expectedGainCentavos:
                                    _expectedSales(selectedProducts) -
                                    _batchCost(selectedProducts),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (_step < 3)
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                if (_step > 1) ...[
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
                                    onPressed: _saving || _isUploadingPhoto
                                        ? null
                                        : () {
                                            if (_step == 1 &&
                                                selectedSupplierId == null) {
                                              _showMessage(
                                                'Select or add a supplier.',
                                              );
                                              return;
                                            }
                                            if (_step == 2) {
                                              if (selectedProducts.isEmpty) {
                                                _showMessage(
                                                  'Select at least one product.',
                                                );
                                                return;
                                              }
                                              for (final product
                                                  in selectedProducts) {
                                                final quantity =
                                                    double.tryParse(
                                                      _quantityController(
                                                        product,
                                                      ).text.trim(),
                                                    );
                                                final cost = double.tryParse(
                                                  _costController(product).text
                                                      .trim(),
                                                );
                                                final average =
                                                    product.isPieceBased
                                                    ? double.tryParse(
                                                        _avgKgPerPieceController(
                                                          product,
                                                        ).text.trim(),
                                                      )
                                                    : null;
                                                if (quantity == null ||
                                                    !quantity.isFinite ||
                                                    quantity <= 0 ||
                                                    cost == null ||
                                                    !cost.isFinite ||
                                                    cost < 0 ||
                                                    (product.isPieceBased &&
                                                        (average == null ||
                                                            !average.isFinite ||
                                                            average <= 0))) {
                                                  _showMessage(
                                                    'Enter valid quantity and cost for ${product.name}.',
                                                  );
                                                  return;
                                                }
                                              }
                                            }
                                            if (_step < 3) {
                                              setState(() {
                                                _supplierId =
                                                    selectedSupplierId;
                                                _step++;
                                              });
                                            } else {
                                              for (final product
                                                  in selectedProducts) {
                                                final price = double.tryParse(
                                                  _priceController(product).text
                                                      .trim(),
                                                );
                                                if (price == null ||
                                                    !price.isFinite ||
                                                    price < 0) {
                                                  setState(
                                                    () => _expandedPriceId =
                                                        product.id,
                                                  );
                                                  _showMessage(
                                                    'Enter a valid selling price for ${product.name}.',
                                                  );
                                                  return;
                                                }
                                              }
                                              _save(products, suppliers);
                                            }
                                          },
                                    child: _saving
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : Text(
                                            _step == 3
                                                ? 'Save to Inventory'
                                                : 'Save & Continue',
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

enum _PhotoAction { camera, gallery, remove, cancel }

class _StockStepHeader extends StatelessWidget {
  const _StockStepHeader({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    const titles = ['Delivery details', 'Meat yield', 'Set prices'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Step $step: ${titles[step - 1]}',
          style: const TextStyle(
            color: AppColors.textMuted,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: List.generate(
            3,
            (index) => Expanded(
              child: Container(
                height: 4,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: index < step
                      ? AppColors.primary
                      : AppColors.photoPlaceholder,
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

class _ButcheredPriceCard extends StatelessWidget {
  const _ButcheredPriceCard({
    required this.product,
    required this.weightKg,
    required this.price,
    required this.expanded,
    required this.onToggle,
    required this.onChanged,
  });

  final Product product;
  final double weightKg;
  final TextEditingController price;
  final bool expanded;
  final VoidCallback onToggle;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final amount = double.tryParse(price.text);
    return SectionCard(
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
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
                        amount == null
                            ? 'No price yet'
                            : '${formatPeso((amount * 100).round())}/kg',
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      amount == null
                          ? 'Not priced'
                          : formatPeso((weightKg * amount * 100).round()),
                    ),
                    TextButton(
                      onPressed: onToggle,
                      child: Text(amount == null ? 'Set price' : 'Edit price'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (expanded) ...[
            const SizedBox(height: 8),
            AppTextField(
              label: 'Selling Price per kg',
              controller: price,
              prefixText: '₱ ',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [DecimalTextInputFormatter()],
              onChanged: onChanged,
              onSubmitted: (_) => onToggle(),
            ),
            if (product.lastPricePerKgCentavos != null)
              Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  label: Text(
                    '${formatPeso(product.lastPricePerKgCentavos!)} · Recent price',
                  ),
                  onPressed: () {
                    final value = (product.lastPricePerKgCentavos! / 100)
                        .toStringAsFixed(2);
                    price.text = value;
                    onChanged(value);
                  },
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: onToggle,
                child: const Text('Done'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
