import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';

class SupplierListScreen extends StatelessWidget {
  const SupplierListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final suppliers = [
      ('Farm Fresh Wholesalers', 'Last delivery Dec 1, 2026'),
      ('Metro Pork Supply', 'Last delivery Nov 27, 2026'),
      ('Bulacan Butcher House', 'Last delivery Nov 20, 2026'),
    ];
    return Scaffold(
      appBar: const KarniAppBar(title: 'Suppliers'),
      floatingActionButton: AddFab(
        tooltip: 'Add supplier',
        heroTag: 'suppliers-add-fab',
        onPressed: () => Navigator.pushNamed(context, '/add-supplier'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
        children: [
          const TextField(
            decoration: InputDecoration(
              hintText: 'Search suppliers',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 10),
          ...suppliers.map((supplier) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              onTap: () => Navigator.pushNamed(context, '/supplier-details'),
              borderRadius: BorderRadius.circular(14),
              child: SectionCard(
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.supplierBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.store_outlined,
                          color: AppColors.supplierFg),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(supplier.$1,
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(supplier.$2,
                              style: const TextStyle(
                                  color: AppColors.textMuted, fontSize: 12)),
                        ],
                      ),
                    ),
                    const StatusPill('Supplier', kind: 'supplier'),
                  ],
                ),
              ),
            ),
          )),
        ],
      ),
    );
  }
}