import 'package:flutter/material.dart';
import 'package:karnisiento/services/auth_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Main items
        ..._buildItems(context),

        // Log Out at the bottom
        _buildLogOut(context),
      ],
    );
  }

  List<Widget> _buildItems(BuildContext context) {
    final items = [
      _MoreItem(
        icon: Icons.person_outlined,
        title: 'My Profile',
        route: AppRoutes.profile,
      ),
      _MoreItem(
        icon: Icons.inventory_2_outlined,
        title: 'Products',
        route: AppRoutes.products,
      ),
      _MoreItem(
        icon: Icons.store_outlined,
        title: 'Suppliers',
        route: AppRoutes.suppliers,
      ),
      _MoreItem(
        icon: Icons.bar_chart_outlined,
        title: 'Reports',
        route: AppRoutes.reports,
      ),
      _MoreItem(
        icon: Icons.archive_outlined,
        title: 'Archived',
        route: AppRoutes.archived,
      ),
    ];

    return items
        .map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SectionCard(
              padding: 0,
              child: ListTile(
                minVerticalPadding: 14,
                leading: Icon(item.icon, color: AppColors.primary),
                title: Text(
                  item.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pushNamed(context, item.route),
              ),
            ),
          ),
        )
        .toList();
  }

  Widget _buildLogOut(BuildContext context) {
    return SectionCard(
      padding: 0,
      child: ListTile(
        minVerticalPadding: 14,
        leading: const Icon(Icons.logout, color: AppColors.debtFg),
        title: const Text(
          'Log Out',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        onTap: () => context.read<AuthService>().signOut(),
      ),
    );
  }
}

class _MoreItem {
  final IconData icon;
  final String title;
  final String route;

  const _MoreItem({
    required this.icon,
    required this.title,
    required this.route,
  });
}
