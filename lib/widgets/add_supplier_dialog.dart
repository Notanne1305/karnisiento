import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:provider/provider.dart';

class AddSupplierDialog extends StatefulWidget {
  const AddSupplierDialog({super.key});

  static Future<String?> show(BuildContext context) => showDialog<String>(
    context: context,
    builder: (_) => const AddSupplierDialog(),
  );

  @override
  State<AddSupplierDialog> createState() => _AddSupplierDialogState();
}

class _AddSupplierDialogState extends State<AddSupplierDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _contactController = TextEditingController();
  final _addressController = TextEditingController();
  final _notesController = TextEditingController();
  String? _errorMessage;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _contactController.dispose();
    _addressController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      final supplierId = await context.read<InventoryService>().createSupplier(
        name: _nameController.text.trim(),
        contactInfo: _contactController.text.trim(),
        address: _addressController.text.trim(),
        notes: _notesController.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(supplierId);
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message ?? error.code);
      }
    } on StateError catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } on ArgumentError catch (error) {
      if (mounted) {
        setState(
          () => _errorMessage =
              error.message?.toString() ?? 'The supplier is invalid.',
        );
      }
    } finally {
      if (mounted && _saving) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add New Supplier'),
      content: SingleChildScrollView(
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
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              TextFormField(
                controller: _nameController,
                enabled: !_saving,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Supplier Name'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a supplier name.'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _contactController,
                enabled: !_saving,
                keyboardType: TextInputType.text,
                decoration: const InputDecoration(
                  labelText: 'Mobile number (optional)',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _addressController,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Address (optional)'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notesController,
                enabled: !_saving,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Notes (optional)'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}
