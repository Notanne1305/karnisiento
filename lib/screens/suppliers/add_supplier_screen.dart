import 'package:flutter/material.dart';
import 'package:karnisiento/models/supplier.dart';
import 'package:karnisiento/services/inventory_service.dart';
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
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _contact.dispose();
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
      final supplier = widget.supplier;
      if (supplier == null) {
        await service.createSupplier(
          name: _name.text,
          contactInfo: _contact.text,
        );
      } else {
        await service.updateSupplier(
          id: supplier.id,
          name: _name.text,
          contactInfo: _contact.text,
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
                      labelText: 'Contact information (optional)',
                      hintText: 'Contact person, phone or address',
                    ),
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
