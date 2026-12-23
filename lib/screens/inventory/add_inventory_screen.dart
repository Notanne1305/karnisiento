import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/stock_source_card.dart';

/// Screen offering the two traceable stock-entry workflows:
/// Live Pig (Own Slaughter) and Already Butchered (Supplier).
class AddInventoryScreen extends StatelessWidget {
  const AddInventoryScreen({super.key, this.initialSupplierId});

  final String? initialSupplierId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const KarniAppBar(title: 'Add Inventory'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.page),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add New Inventory',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.onPrimary,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Choose the source of your incoming pork stock to keep batches and costs traceable.',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppColors.onPrimaryMuted,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.page),
            StockSourceCard(
              assetPath: 'assets/live_pig.png',
              fallbackIcon: Icons.kitchen_rounded,
              title: 'Live Pig (Own Slaughter)',
              subtitle: 'Record live-pig purchase, slaughter expenses, meat-cut yields, and prices.',
              onTap: () => Navigator.pushNamed(
                context,
                AppRoutes.livePig,
                arguments: initialSupplierId,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            StockSourceCard(
              assetPath: 'assets/butchered_pig.png',
              fallbackIcon: Icons.local_shipping_outlined,
              title: 'Already Butchered (Supplier)',
              subtitle: 'Record ready-to-sell pork cuts delivered by external farms or wholesalers.',
              onTap: () =>
                  Navigator.pushNamed(
                    context,
                    AppRoutes.butcheredMeat,
                    arguments: initialSupplierId,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
