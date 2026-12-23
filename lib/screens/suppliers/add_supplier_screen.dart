import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:karnisiento/services/cloudinary_service.dart';
import 'package:karnisiento/models/supplier.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/widgets/customer_photo.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class AddSupplierScreen extends StatefulWidget {
  const AddSupplierScreen({super.key, this.supplier});
  final Supplier? supplier;

  @override
  State<AddSupplierScreen> createState() => _AddSupplierScreenState();
}

class _AddSupplierScreenState extends State<AddSupplierScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.supplier?.name);
  late final _contact = TextEditingController(
    text: widget.supplier?.contactInfo,
  );
  late final _address = TextEditingController(text: widget.supplier?.address);
  late final _notes = TextEditingController(text: widget.supplier?.notes);
  XFile? _photo;
  Uint8List? _photoBytes;
  bool _removePhoto = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _contact.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final service = context.read<InventoryService>();
      String? photoUrl;
      if (_photo != null) {
        photoUrl = (await CloudinaryService().uploadCustomerPhoto(_photo!)).url;
      }
      if (!mounted) return;
      final supplier = widget.supplier;
      if (supplier == null) {
        await service.createSupplier(
          name: _name.text,
          contactInfo: _contact.text,
          address: _address.text,
          notes: _notes.text,
          photoUrl: photoUrl,
        );
      } else {
        await service.updateSupplier(
          id: supplier.id,
          name: _name.text,
          contactInfo: _contact.text,
          address: _address.text,
          notes: _notes.text,
          photoUrl: photoUrl,
          removePhoto: _removePhoto,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Could not save supplier. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _choosePhoto() async {
    try {
      final photo = await pickCustomerPhoto(context);
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      setState(() { _photo = photo; _photoBytes = bytes; _removePhoto = false; });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open the photo.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: KarniAppBar(
      title: widget.supplier == null ? 'Add Supplier' : 'Edit Supplier',
    ),
    body: SafeArea(
      child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 40,
                          backgroundImage: _photoBytes != null
                              ? MemoryImage(_photoBytes!)
                              : (!_removePhoto && widget.supplier?.photoUrl?.isNotEmpty == true
                                  ? NetworkImage(widget.supplier!.photoUrl!)
                                  : null),
                          child: _photoBytes == null &&
                                  (_removePhoto || widget.supplier?.photoUrl?.isNotEmpty != true)
                              ? const Icon(Icons.store_outlined, size: 34)
                              : null,
                        ),
                        TextButton.icon(
                          onPressed: _saving ? null : _choosePhoto,
                          icon: const Icon(Icons.add_a_photo_outlined),
                          label: Text(widget.supplier?.photoUrl == null && _photo == null
                              ? 'Add photo (optional)' : 'Change photo'),
                        ),
                        if (_photo != null || widget.supplier?.photoUrl?.isNotEmpty == true)
                          TextButton(
                            onPressed: _saving ? null : () => setState(() {
                              _photo = null; _photoBytes = null; _removePhoto = true;
                            }),
                            child: const Text('Remove photo'),
                          ),
                      ],
                    ),
                  ),
                  TextFormField(
                    controller: _name,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Supplier name',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a supplier name.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _contact,
                    enabled: !_saving,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Mobile number (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _address,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Address (optional)'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notes,
                    enabled: !_saving,
                    minLines: 2,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Notes (optional)'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.all(14),
      child: FilledButton(
        onPressed: _saving ? null : _save,
        child: _saving
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(widget.supplier == null ? 'Add Supplier' : 'Save Changes'),
      ),
    ),
  );
}
