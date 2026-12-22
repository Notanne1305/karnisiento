import 'package:flutter/material.dart';
import 'package:karnisiento/widgets/customer_picker.dart';
import 'package:karnisiento/widgets/app_bar.dart';

class AddCustomerScreen extends StatelessWidget {
  const AddCustomerScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const KarniAppBar(title: 'Add Customer'),
    body: Center(
      child: FilledButton(
        onPressed: () async {
          final result = await showDialog(
            context: context,
            builder: (_) => const CustomerForm(),
          );
          if (result != null && context.mounted) Navigator.pop(context);
        },
        child: const Text('Enter customer details'),
      ),
    ),
  );
}
