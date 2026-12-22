import 'package:flutter/material.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';

class AddSupplierScreen extends StatelessWidget {
  const AddSupplierScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const KarniAppBar(title: 'Add Supplier'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: const [
            AppTextField(label: 'Name', hint: 'Supplier name'),
            SizedBox(height: 10),
            AppTextField(label: 'Contact Person', hint: 'Full name'),
            SizedBox(height: 10),
            AppTextField(label: 'Number', hint: 'Mobile number', keyboardType: TextInputType.phone),
            SizedBox(height: 10),
            AppTextField(label: 'Address', hint: 'Address'),
            SizedBox(height: 10),
            AppTextField(label: 'Notes', hint: 'Optional notes'),
            SizedBox(height: 14),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(14),
        child: ElevatedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Save'),
        ),
      ),
    );
  }
}