import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';

class SupplierDetailsScreen extends StatelessWidget {
  const SupplierDetailsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const KarniAppBar(title: 'Supplier Details'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            const SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Farm Fresh Wholesalers',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  SizedBox(height: 6),
                  Text('Contact: Miguel Santos',
                      style: TextStyle(color: AppColors.textMuted)),
                  Text('0918 222 3344',
                      style: TextStyle(color: AppColors.textMuted)),
                  SizedBox(height: 8),
                  StatusPill('Supplier', kind: 'supplier'),
                ],
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: () => Navigator.pushNamed(context, '/butchered-meat'),
              child: const Text('Record Delivery'),
            ),
            const SizedBox(height: 14),
            const Text('Delivery History',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const SectionCard(
              child: Column(
                children: [
                  _DeliveryRow('Dec 1, 2026', '₱18,500'),
                  Divider(),
                  _DeliveryRow('Nov 27, 2026', '₱15,200'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeliveryRow extends StatelessWidget {
  const _DeliveryRow(this.date, this.amount);
  final String date, amount;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(date, style: const TextStyle(fontWeight: FontWeight.w700)),
        Text(amount,
            style: const TextStyle(
                color: AppColors.primary, fontWeight: FontWeight.w800)),
      ],
    );
  }
}