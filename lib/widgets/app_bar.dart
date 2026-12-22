import 'package:flutter/material.dart';
import 'package:karnisiento/utils/app_colors.dart';

/// Branded top app bar for the five primary tabs
/// (Home, Sales, Inventory, Customers, More).
class KarniBrandAppBar extends StatelessWidget implements PreferredSizeWidget {
  const KarniBrandAppBar({
    super.key,
    this.onNotificationsTap,
    this.notificationCount = 0,
  });

  final VoidCallback? onNotificationsTap;
  final int notificationCount;

  static const double _toolbarHeight = 68;

  @override
  Size get preferredSize => const Size.fromHeight(_toolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      toolbarHeight: _toolbarHeight,
      backgroundColor: AppColors.surface,
      surfaceTintColor: AppColors.surface,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: AppColors.shadowLight,
      titleSpacing: 16,
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.asset(
              'assets/sp_logo.png',
              width: 40,
              height: 40,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                RichText(
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  text: TextSpan(
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                    children: const [
                      TextSpan(
                        text: 'Karni',
                        style: TextStyle(color: AppColors.text),
                      ),
                      TextSpan(
                        text: 'Siento',
                        style: TextStyle(color: AppColors.primary),
                      ),
                    ],
                  ),
                ),
                Text(
                  'Kasama mo, syento porsyento',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontSize: 11.5),
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (onNotificationsTap != null)
          IconButton(
            tooltip: 'Alerts and notifications',
            onPressed: onNotificationsTap,
            icon: Badge(
              isLabelVisible: notificationCount > 0,
              backgroundColor: AppColors.debtFg,
              label: Text(
                notificationCount > 9 ? '9+' : '$notificationCount',
                style: const TextStyle(
                  color: AppColors.onPrimary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Icon(
                Icons.notifications_none_rounded,
                color: AppColors.text,
              ),
            ),
          ),
      ],
    );
  }
}

class KarniAppBar extends StatelessWidget implements PreferredSizeWidget {
  const KarniAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.actions,
  });

  final String title;
  final String? subtitle;
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: subtitle == null
          ? Text(title)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title),
                Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
      actions: actions,
    );
  }
}
