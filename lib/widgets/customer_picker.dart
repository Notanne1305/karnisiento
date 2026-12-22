import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:karnisiento/services/cloudinary_service.dart';
import 'package:karnisiento/widgets/customer_photo.dart';
import 'package:karnisiento/models/customer.dart';
import 'package:karnisiento/services/sales_service.dart';
import 'package:karnisiento/utils/customer_validation.dart';
import 'package:provider/provider.dart';

class CustomerPicker extends StatefulWidget {
  const CustomerPicker({super.key, this.allowWalkIn = true});
  final bool allowWalkIn;
  static Future<({bool chosen, Customer? customer})?> show(
    BuildContext context, {
    bool allowWalkIn = true,
  }) => showDialog<({bool chosen, Customer? customer})>(
    context: context,
    builder: (_) => CustomerPicker(allowWalkIn: allowWalkIn),
  );
  @override
  State<CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<CustomerPicker> {
  late final Stream<List<Customer>> _customers;
  String _search = '';
  @override
  void initState() {
    super.initState();
    _customers = context.read<SalesService>().watchCustomers();
  }

  Future<void> _add() async {
    final customer = await showDialog<Customer>(
      context: context,
      builder: (_) => const CustomerForm(),
    );
    if (mounted && customer != null) {
      Navigator.pop(context, (chosen: true, customer: customer));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Choose customer'),
    content: SizedBox(
      width: 400,
      height: 360,
      child: Column(
        children: [
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search customers',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) =>
                setState(() => _search = value.trim().toLowerCase()),
          ),
          if (widget.allowWalkIn)
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Walk-in customer'),
              onTap: () =>
                  Navigator.pop(context, (chosen: true, customer: null)),
            ),
          Expanded(
            child: StreamBuilder<List<Customer>>(
              stream: _customers,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text('Could not load customers: ${snapshot.error}');
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final customers = snapshot.data!
                    .where(
                      (c) =>
                          c.name.toLowerCase().contains(_search) ||
                          c.contact.contains(_search),
                    )
                    .toList();
                if (customers.isEmpty) {
                  return const Center(child: Text('No matching customers.'));
                }
                return ListView(
                  children: [
                    for (final customer in customers)
                      ListTile(
                        leading: CustomerAvatar(photoUrl: customer.photoUrl),
                        title: Text(customer.name),
                        subtitle: customer.contact.isEmpty
                            ? null
                            : Text(customer.contact),
                        onTap: () => Navigator.pop(context, (
                          chosen: true,
                          customer: customer,
                        )),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton.icon(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt),
        label: const Text('New customer'),
      ),
    ],
  );
}

class CustomerForm extends StatefulWidget {
  const CustomerForm({super.key, this.customer});
  final Customer? customer;
  @override
  State<CustomerForm> createState() => _CustomerFormState();
}

class _CustomerFormState extends State<CustomerForm> {
  final _name = TextEditingController();
  final _contact = TextEditingController();
  final _address = TextEditingController();
  final _notes = TextEditingController();
  XFile? _photo;
  Uint8List? _photoBytes;
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    final customer = widget.customer;
    if (customer == null) return;
    _name.text = customer.name;
    _contact.text = customer.contact;
    _address.text = customer.address;
    _notes.text = customer.notes;
  }

  @override
  void dispose() {
    for (final c in [_name, _contact, _address, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    try {
      validateCustomerDetails(
        name: _name.text,
        mobile: _contact.text,
        address: _address.text,
      );
    } on FormatException catch (error) {
      setState(() => _error = error.message);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final photoUrl = _photo == null
          ? widget.customer?.photoUrl
          : (await CloudinaryService().uploadCustomerPhoto(_photo!)).url;
      if (!mounted) return;
      final service = context.read<SalesService>();
      final existing = widget.customer;
      final String id;
      if (existing == null) {
        id = await service.createCustomer(
          name: _name.text,
          contact: _contact.text,
          address: _address.text,
          notes: _notes.text,
          photoUrl: photoUrl,
        );
      } else {
        id = existing.id;
        await service.updateCustomerDetails(
          id: id,
          name: _name.text,
          contact: _contact.text,
          address: _address.text,
          notes: _notes.text,
          photoUrl: photoUrl,
        );
      }
      if (!mounted) return;
      Navigator.pop(
        context,
        Customer(
          id: id,
          name: _name.text.trim(),
          contact: normalizeCustomerMobile(_contact.text),
          address: _address.text.trim(),
          notes: _notes.text.trim(),
          photoUrl: photoUrl,
          outstandingBalance: existing?.outstandingBalance ?? 0,
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _choosePhoto() async {
    try {
      final photo = await pickCustomerPhoto(context);
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      if (mounted) {
        setState(() {
          _photo = photo;
          _photoBytes = bytes;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open the photo.');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
    actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
    title: Text(widget.customer == null ? 'New customer' : 'Edit customer'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_photoBytes != null)
            CircleAvatar(radius: 40, backgroundImage: MemoryImage(_photoBytes!))
          else
            CustomerAvatar(photoUrl: widget.customer?.photoUrl, radius: 40),
          TextButton.icon(
            onPressed: _saving ? null : _choosePhoto,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(
              _photo == null ? 'Add photo (optional)' : 'Change photo',
            ),
          ),
          if (_photo != null)
            TextButton(
              onPressed: _saving
                  ? null
                  : () => setState(() {
                      _photo = null;
                      _photoBytes = null;
                    }),
              child: const Text('Remove photo'),
            ),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Name (required)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _contact,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Mobile number (required)',
              hintText: '09171234567',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _address,
            decoration: const InputDecoration(labelText: 'Address (required)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            decoration: const InputDecoration(labelText: 'Notes (optional)'),
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(widget.customer == null ? 'Save customer' : 'Save changes'),
      ),
    ],
  );
}
