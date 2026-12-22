import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:karnisiento/models/product.dart';
import 'package:karnisiento/services/cloudinary_service.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/product_list_tile.dart';
import 'package:provider/provider.dart';

class EditProductDialog extends StatefulWidget {
  const EditProductDialog({
    super.key,
    required this.product,
    required this.existingNames,
    this.pickImage,
  });
  final Product product;
  final Set<String> existingNames;
  final Future<XFile?> Function(ImageSource source)? pickImage;

  @override
  State<EditProductDialog> createState() => _EditProductDialogState();
}

class _EditProductDialogState extends State<EditProductDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.product.name);
  late final _price = TextEditingController(
    text: (widget.product.pricePerKgCentavos / 100).toStringAsFixed(2),
  );
  late final _threshold = TextEditingController(
    text: widget.product.lowStockKg.toString(),
  );
  late final _weight = TextEditingController(
    text: widget.product.avgKgPerPiece?.toString() ?? '',
  );
  bool _saving = false;
  String? _error;
  XFile? _photo;
  Uint8List? _photoBytes;
  bool _removePhoto = false;

  Future<void> _pickPhoto() async {
    final supportsCamera =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final source = await showDialog<ImageSource>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Add a picture'),
        children: [
          if (supportsCamera)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, ImageSource.camera),
              child: const Text('Take a photo'),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, ImageSource.gallery),
            child: const Text('Choose from gallery'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (!mounted || source == null) return;
    try {
      final photo = widget.pickImage != null
          ? await widget.pickImage!(source)
          : await ImagePicker().pickImage(
              source: source,
              maxWidth: 1024,
              imageQuality: 80,
            );
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo = photo;
        _photoBytes = bytes;
        _removePhoto = false;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not select the picture. Try choosing it from the gallery.',
        );
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _threshold.dispose();
    _weight.dispose();
    super.dispose();
  }

  String? _number(String? value, {bool positive = false}) {
    final number = double.tryParse(value?.trim() ?? '');
    if (number == null ||
        !number.isFinite ||
        (positive ? number <= 0 : number < 0)) {
      return positive
          ? 'Enter a weight greater than zero.'
          : 'Enter a valid non-negative number.';
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      String? photoUrl;
      String? photoPublicId;
      if (_photo != null) {
        final uploaded = await context
            .read<CloudinaryService>()
            .uploadPartPhoto(_photo!);
        photoUrl = uploaded.url;
        photoPublicId = uploaded.publicId;
        if (!mounted) return;
      }
      await context.read<InventoryService>().updateProduct(
        productId: widget.product.id,
        name: _name.text,
        pricePerKgCentavos: (double.parse(_price.text.trim()) * 100).round(),
        lowStockKg: double.parse(_threshold.text.trim()),
        avgKgPerPiece: widget.product.isPieceBased
            ? double.parse(_weight.text.trim())
            : null,
        photoUrl: photoUrl,
        photoPublicId: photoPublicId,
        removePhoto: _removePhoto,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is StateError
              ? error.message
              : 'Could not save product. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Dialog(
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
                  'Edit Product',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Form(
                  key: _form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Product Name',
                        ),
                        validator: (value) {
                          final name = value?.trim().toLowerCase() ?? '';
                          if (name.isEmpty) return 'Enter a product name.';
                          if (widget.existingNames.any(
                            (item) => item.trim().toLowerCase() == name,
                          )) {
                            return 'This product is already in the list.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _price,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Catalog selling price per kg',
                          prefixText: '₱ ',
                        ),
                        validator: _number,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _threshold,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Low stock threshold (kg)',
                        ),
                        validator: _number,
                      ),
                      if (widget.product.isPieceBased) ...[
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _weight,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Average weight per piece (kg)',
                          ),
                          validator: (value) => _number(value, positive: true),
                        ),
                      ],
                      const SizedBox(height: 10),
                      if (_photoBytes != null)
                        Image.memory(
                          _photoBytes!,
                          height: 100,
                          fit: BoxFit.contain,
                        )
                      else
                        ProductPhoto(
                          photoUrl: _removePhoto
                              ? null
                              : widget.product.photoUrl,
                          name: widget.product.name,
                          size: 100,
                        ),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _pickPhoto,
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: const Text('Change picture'),
                      ),
                      if (_photo != null)
                        const Text(
                          'Save Product to upload this picture.',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      if (_photo != null ||
                          (!_removePhoto && widget.product.photoUrl != null))
                        TextButton(
                          onPressed: _saving
                              ? null
                              : () => setState(() {
                                  _photo = null;
                                  _photoBytes = null;
                                  _removePhoto = true;
                                }),
                          child: const Text('Remove picture'),
                        ),
                      const SizedBox(height: 10),
                      Text(
                        'Selling unit: ${widget.product.sellUnit}',
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Catalog price changes apply to future stock receipts. Existing lot prices are unchanged.',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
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
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Saving…' : 'Save Product'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
