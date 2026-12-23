import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:karnisiento/services/cloudinary_service.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class AddProductDialog extends StatefulWidget {
  const AddProductDialog({super.key, this.existingNames = const {}, this.customPart = false});

  final Set<String> existingNames;
  final bool customPart;

  static Future<String?> show(BuildContext context, {
    Set<String> existingNames = const {},
    bool customPart = false,
  }) => showDialog<String>(
    context: context,
    builder: (_) => AddProductDialog(existingNames: existingNames, customPart: customPart),
  );

  @override
  State<AddProductDialog> createState() => _AddProductDialogState();
}

class _AddProductDialogState extends State<AddProductDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _thresholdController = TextEditingController(text: '5');
  String _sellUnit = 'kg';
  XFile? _photoFile;
  Uint8List? _photoBytes;
  String? _photoUrl;
  String? _photoPublicId;
  String? _uploadError;
  String? _errorMessage;
  bool _uploading = false;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _thresholdController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_uploading || !_formKey.currentState!.validate()) return;
    if (_photoFile != null && _photoUrl == null) {
      await _uploadPhoto();
      if (!mounted || _photoUrl == null) return;
    }
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      final productId = await context.read<InventoryService>().createProduct(
        name: _nameController.text.trim(),
        pricePerKgCentavos: 0,
        costCentavos: 0,
        sellUnit: _sellUnit,
        lowStockKg: double.parse(_thresholdController.text.trim()),
        photoUrl: _photoUrl,
        photoPublicId: _photoPublicId,
      );
      if (mounted) {
        Navigator.of(context).pop(productId);
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message ?? error.code);
      }
    } on StateError catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } on ArgumentError catch (error) {
      if (mounted) {
        setState(
          () => _errorMessage =
              error.message?.toString() ?? 'The product is invalid.',
        );
      }
    } finally {
      if (mounted && _saving) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _choosePhoto() async {
    final source = await showDialog<ImageSource>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Add a picture'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, ImageSource.camera),
            child: const ListTile(
              leading: Icon(Icons.camera_alt_outlined),
              title: Text('Take a photo'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, ImageSource.gallery),
            child: const ListTile(
              leading: Icon(Icons.photo_library_outlined),
              title: Text('Choose from gallery'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context),
            child: const ListTile(
              leading: Icon(Icons.close),
              title: Text('Cancel'),
            ),
          ),
        ],
      ),
    );
    if (!mounted || source == null) return;

    try {
      final image = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1024,
        imageQuality: 80,
      );
      if (!mounted || image == null) return;
      setState(() {
        _photoFile = image;
        _photoBytes = null;
        _photoUrl = null;
        _photoPublicId = null;
        _uploadError = null;
      });
      await _uploadPhoto();
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _uploadError =
              error.code.toLowerCase().contains('permission') ||
                  error.code.toLowerCase().contains('denied')
              ? 'Photo permission denied.'
              : 'Could not select that photo.',
        );
      }
    } on Exception {
      if (mounted) {
        setState(() => _uploadError = 'Could not select that photo.');
      }
    }
  }

  Future<void> _uploadPhoto() async {
    final image = _photoFile;
    if (image == null || _uploading) return;
    setState(() {
      _uploading = true;
      _uploadError = null;
    });
    try {
      final bytes = await image.readAsBytes();
      if (!mounted || !identical(_photoFile, image)) return;
      setState(() => _photoBytes = bytes);
      final uploaded = await context.read<CloudinaryService>().uploadPartPhoto(
        image,
      );
      if (!mounted || !identical(_photoFile, image)) return;
      setState(() {
        _photoUrl = uploaded.url;
        _photoPublicId = uploaded.publicId;
      });
    } on StateError catch (error) {
      if (mounted && identical(_photoFile, image)) {
        setState(() => _uploadError = error.message);
      }
    } on Exception catch (error) {
      if (mounted && identical(_photoFile, image)) {
        setState(() => _uploadError = 'Could not upload photo: $error');
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _removePhoto() {
    setState(() {
      _photoFile = null;
      _photoBytes = null;
      _photoUrl = null;
      _photoPublicId = null;
      _uploadError = null;
    });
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
                  widget.customPart ? 'Add Custom Part' : 'Add New Product',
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
                      TextFormField(
                        controller: _nameController,
                        enabled: !_saving,
                        autofocus: true,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Product Name',
                        ),
                        validator: (value) {
                          final name = value?.trim().toLowerCase() ?? '';
                          if (name.isEmpty) return 'Enter a product name.';
                          if (widget.existingNames.any(
                            (existing) => existing.trim().toLowerCase() == name,
                          )) {
                            return 'This product is already in the list.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: _sellUnit,
                        decoration: const InputDecoration(labelText: 'Selling unit'),
                        items: const [
                          DropdownMenuItem(value: 'kg', child: Text('Kilogram (kg)')),
                          DropdownMenuItem(value: 'pc', child: Text('Piece (pc)')),
                        ],
                        onChanged: _saving ? null : (value) {
                          if (value == null) return;
                          setState(() {
                            _sellUnit = value;
                            _thresholdController.text = value == 'pc' ? '2' : '5';
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _thresholdController,
                        enabled: !_saving,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [DecimalTextInputFormatter()],
                        decoration: InputDecoration(
                          labelText: 'Low stock threshold (${_sellUnit == 'pc' ? 'pcs' : 'kg'})',
                        ),
                        validator: (value) {
                          final threshold = double.tryParse(value?.trim() ?? '');
                          return threshold == null || !threshold.isFinite || threshold < 0
                              ? 'Enter a valid threshold.' : null;
                        },
                      ),
                      const SizedBox(height: 10),
                      SectionCard(
                        color: AppColors.surface,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Product picture (optional)',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            if (_photoBytes != null)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.memory(
                                  _photoBytes!,
                                  height: 140,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                ),
                              )
                            else
                              const Text(
                                'Add a picture for this product, if available.',
                              ),
                            if (_uploading) ...[
                              const SizedBox(height: 10),
                              const LinearProgressIndicator(),
                              const SizedBox(height: 6),
                              const Text('Uploading picture...'),
                            ],
                            if (_uploadError != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _uploadError!,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                              if (_photoFile != null && !_uploading)
                                TextButton(
                                  onPressed: _uploadPhoto,
                                  child: const Text('Retry'),
                                ),
                            ],
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: _saving || _uploading
                                  ? null
                                  : _choosePhoto,
                              icon: const Icon(Icons.add_a_photo_outlined),
                              label: Text(
                                _photoFile == null
                                    ? 'Upload Picture'
                                    : 'Replace Picture',
                              ),
                            ),
                            if (_photoFile != null)
                              TextButton.icon(
                                onPressed: _saving || _uploading
                                    ? null
                                    : _removePhoto,
                                icon: const Icon(Icons.delete_outline),
                                label: const Text('Remove picture'),
                              ),
                          ],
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
                    onPressed: _saving || _uploading
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: _saving || _uploading ? null : _save,
                    child: _saving || _uploading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save Product'),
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
