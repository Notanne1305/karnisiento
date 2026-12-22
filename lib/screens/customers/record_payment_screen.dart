import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';

class RecordPaymentScreen extends StatefulWidget {
  const RecordPaymentScreen({super.key});

  @override
  State<RecordPaymentScreen> createState() => _RecordPaymentScreenState();
}

class _RecordPaymentScreenState extends State<RecordPaymentScreen> {
  String method = 'Cash';
  final amount = TextEditingController();

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const KarniAppBar(title: 'Record Payment'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            const SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Juan Dela Cruz',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  SizedBox(height: 6),
                  Text('Current balance',
                      style: TextStyle(color: AppColors.textMuted)),
                  Text('₱1,500',
                      style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 26,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            const SizedBox(height: 10),
            AppTextField(
              label: 'Amount Received',
              controller: amount,
              hint: '₱',
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 10),
            const AppTextField(
              label: 'Payment Date',
              hint: 'Dec 2, 2026',
              readOnly: true,
            ),
            const SizedBox(height: 10),
            const Text('Payment Method',
                style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: ['Cash', 'GCash', 'Other'].map((name) {
                final selected = method == name;
                return ChoiceChip(
                  label: Text(name),
                  selected: selected,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : AppColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                  onSelected: (_) => setState(() => method = name),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            const SectionCard(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Balance after payment',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  Text('₱1,500',
                      style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 20,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Save Payment'),
            ),
          ],
        ),
      ),
    );
  }
}