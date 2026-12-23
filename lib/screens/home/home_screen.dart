import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:karnisiento/models/dashboard_data.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/screens/customers/customer_list_screen.dart';
import 'package:karnisiento/screens/inventory/product_stock_details_screen.dart';
import 'package:karnisiento/screens/inventory/inventory_screen.dart';
import 'package:karnisiento/screens/more/more_screen.dart';
import 'package:karnisiento/screens/sales/transaction_history_screen.dart';
import 'package:karnisiento/services/dashboard_provider.dart';
import 'package:karnisiento/services/inventory_service.dart';
import 'package:karnisiento/services/inventory_stock_provider.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/utils/app_routes.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/bottom_nav.dart';
import 'package:karnisiento/widgets/customer_photo.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

/// Root shell holding the five primary destinations and the Home dashboard.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.initialIndex = homeTab});

  static const int homeTab = 0;
  static const int salesTab = 1;
  static const int inventoryTab = 2;
  static const int customersTab = 3;
  static const int moreTab = 4;

  final int initialIndex;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late int _selectedIndex;
  String? _customerFilter;
  int _customerFilterVersion = 0;
  InventoryArguments? _inventoryArguments;
  int _inventoryFilterVersion = 0;
  late final Stream<List<LivePigRegistration>> _pendingLivePigStream;

  @override
  void initState() {
    super.initState();
    _pendingLivePigStream = context
        .read<InventoryService>()
        .watchPendingLivePigRegistrations();
    _selectedIndex = widget.initialIndex.clamp(
      HomeScreen.homeTab,
      HomeScreen.moreTab,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<DashboardProvider>().load();
    });
  }

  void _openTab(int index) {
    setState(() => _selectedIndex = index);
    if (index == HomeScreen.homeTab) {
      context.read<DashboardProvider>().load(refresh: true);
    }
  }

  void _openCustomersWithFilter(String filter) {
    setState(() {
      _customerFilter = filter;
      _customerFilterVersion++;
      _selectedIndex = HomeScreen.customersTab;
    });
  }

  void _openInventoryWithFilter(String filter) {
    setState(() {
      _inventoryArguments = InventoryArguments(
        view: filter == 'Pending' ? InventoryView.batches : InventoryView.stock,
        filter: filter,
      );
      _inventoryFilterVersion++;
      _selectedIndex = HomeScreen.inventoryTab;
    });
  }

  void _showNotificationsSheet(DashboardData? data) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            0,
            AppSpacing.page,
            AppSpacing.page,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Needs attention',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              if (data == null || data.attentionRowCount == 0)
                const SectionCard(
                  padding: 0,
                  child: AttentionRow(
                    label: 'All caught up',
                    leadingIcon: Icons.check_circle_rounded,
                    leadingIconColor: AppColors.paidFg,
                  ),
                )
              else
                SectionCard(
                  padding: 0,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: _buildAttentionRows(
                      data,
                      onAction: (action) {
                        Navigator.pop(sheetContext);
                        action();
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildAttentionRows(
    DashboardData data, {
    int pendingLivePigCount = 0,
    void Function(VoidCallback action)? onAction,
  }) {
    final rows = <Widget>[];
    void trigger(VoidCallback action) {
      if (onAction != null) {
        onAction(action);
      } else {
        action();
      }
    }

    if (data.dueTodayCount > 0) {
      final noun = data.dueTodayCount == 1 ? 'debt' : 'debts';
      rows.add(
        AttentionRow(
          label: '${data.dueTodayCount} $noun due today',
          trailingText: formatPeso(data.dueTodayAmountCentavos),
          dotColor: AppColors.partialFg,
          onTap: () => trigger(() => _openCustomersWithFilter('Due Today')),
        ),
      );
    }
    if (data.overdueCount > 0) {
      rows.add(
        AttentionRow(
          label: '${data.overdueCount} overdue',
          trailingText: formatPeso(data.overdueAmountCentavos),
          dotColor: AppColors.debtFg,
          onTap: () => trigger(() => _openCustomersWithFilter('Overdue')),
        ),
      );
    }
    if (data.lowStockCount > 0) {
      final noun = data.lowStockCount == 1 ? 'item' : 'items';
      rows.add(
        AttentionRow(
          label: '${data.lowStockCount} $noun low on stock',
          trailingText: '${data.lowStockCount}',
          dotColor: AppColors.partialFg,
          onTap: () => trigger(() => _openInventoryWithFilter('Low stock')),
        ),
      );
    }
    if (pendingLivePigCount > 0) {
      rows.add(
        AttentionRow(
          label:
              '$pendingLivePigCount pending live pig '
              '${pendingLivePigCount == 1 ? 'batch' : 'batches'}',
          dotColor: AppColors.partialFg,
          onTap: () => trigger(() => _openInventoryWithFilter('Pending')),
        ),
      );
    }

    if (rows.isEmpty) {
      return const [
        AttentionRow(
          label: 'All caught up',
          leadingIcon: Icons.check_circle_rounded,
          leadingIconColor: AppColors.paidFg,
        ),
      ];
    }

    final divided = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) divided.add(const Divider(height: 1));
      divided.add(rows[i]);
    }
    return divided;
  }

  @override
  Widget build(BuildContext context) {
    final dashboardState = context.watch<DashboardProvider>().state;
    final attentionCount = dashboardState.data?.attentionRowCount ?? 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: KarniBrandAppBar(
        notificationCount: attentionCount,
        onNotificationsTap: () => _showNotificationsSheet(dashboardState.data),
      ),
      body: SafeArea(
        child: _selectedIndex == HomeScreen.homeTab
            ? _buildHome(context, dashboardState)
            : [
                const TransactionHistoryScreen(),
                InventoryScreen(
                  embedded: true,
                  arguments: _inventoryArguments,
                  filterVersion: _inventoryFilterVersion,
                ),
                CustomerListScreen(
                  initialFilter: _customerFilter,
                  filterVersion: _customerFilterVersion,
                ),
                const MoreScreen(),
              ][_selectedIndex - 1],
      ),
      bottomNavigationBar: KarniBottomNav(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _openTab,
      ),
    );
  }

  Widget _buildHome(BuildContext context, DashboardState state) {
    final provider = context.read<DashboardProvider>();
    final now = DateTime.now();
    final greeting = _greetingForHour(now.hour);
    final dateText = DateFormat('EEE, MMM d').format(now);

    if (state.isLoading && !state.hasData) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => provider.load(refresh: true),
        child: _HomeSkeleton(greeting: greeting, dateText: dateText),
      );
    }

    if (state.hasError && !state.hasData) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => provider.load(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.page),
          children: [
            _GreetingLine(greeting: greeting, dateText: dateText),
            const SizedBox(height: AppSpacing.md),
            ErrorState(
              message:
                  state.errorMessage ?? 'Could not load dashboard summary.',
              onRetry: () => provider.load(),
            ),
          ],
        ),
      );
    }

    final data = state.data!;
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () => provider.load(refresh: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.page),
        children: [
          if (data.isFromCache) ...[
            const OfflineBanner(),
            const SizedBox(height: AppSpacing.md),
          ] else if (state.hasError && state.errorMessage != null) ...[
            OfflineBanner(message: state.errorMessage!),
            const SizedBox(height: AppSpacing.md),
          ],
          _GreetingLine(greeting: greeting, dateText: dateText),
          const SizedBox(height: AppSpacing.md),

          // 1. HeroSalesCard
          HeroSalesCard(
            todaySalesCentavos: data.todaySalesCentavos,
            salesDeltaPercent: data.salesDeltaPercent,
            last7DaysSalesCentavos: data.last7DaysSalesCentavos,
            cashCollectedTodayCentavos: data.cashCollectedTodayCentavos,
            receivablesCentavos: data.receivablesCentavos,
            onTap: () => Navigator.pushNamed(context, AppRoutes.reports),
          ),
          const SizedBox(height: AppSpacing.md),

          // 2. Quick actions 2x2 grid
          _QuickActionsGrid(
            onNewSale: () => Navigator.pushNamed(context, AppRoutes.pos),
            onAddStock: () =>
                Navigator.pushNamed(context, AppRoutes.addInventory),
            onRecordPayment: () => _openCustomersWithFilter('With Balance'),
            onReports: () => Navigator.pushNamed(context, AppRoutes.reports),
          ),
          const SizedBox(height: AppSpacing.md),

          // 3. Needs attention
          const SectionHeader(title: 'Needs attention'),
          const SizedBox(height: AppSpacing.sm),
          StreamBuilder<List<LivePigRegistration>>(
            stream: _pendingLivePigStream,
            builder: (context, pendingSnapshot) {
              return SectionCard(
                padding: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: _buildAttentionRows(
                    data,
                    pendingLivePigCount: pendingSnapshot.data?.length ?? 0,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),

          // 4. Stock snapshot
          const SectionHeader(title: 'Stock snapshot'),
          const SizedBox(height: AppSpacing.sm),
          if (data.stockSnapshot.isEmpty)
            const SectionCard(
              padding: 0,
              child: EmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'No active products',
                subtitle: 'Add stock to track your meat cuts here.',
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < data.stockSnapshot.length; i++) ...[
                    if (i > 0) const SizedBox(width: AppSpacing.md),
                    StockLevelCard(
                      item: data.stockSnapshot[i],
                      onTap: () =>
                          _openStockSnapshotItem(data.stockSnapshot[i]),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.md),

          // 5. Recent transactions
          SectionHeader(
            title: 'Recent transactions',
            actionLabel: 'See all',
            onAction: () => _openTab(HomeScreen.salesTab),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (data.recentTransactions.isEmpty)
            const SectionCard(
              padding: 0,
              child: EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'No recent transactions',
                subtitle: 'Tap New Sale to record your first sale.',
              ),
            )
          else
            ...data.recentTransactions.map(
              (tx) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: _RecentTransactionRow(
                  item: tx,
                  onTap: () => Navigator.pushNamed(context, AppRoutes.receipt),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _openStockSnapshotItem(StockSnapshotItem item) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ProductStockDetailsScreen(productId: item.product.id),
      ),
    );
  }

  static String _greetingForHour(int hour) {
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }
}

class _GreetingLine extends StatelessWidget {
  const _GreetingLine({required this.greeting, required this.dateText});

  final String greeting;
  final String dateText;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(greeting, style: Theme.of(context).textTheme.titleLarge),
        Text(
          dateText,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _QuickActionsGrid extends StatelessWidget {
  const _QuickActionsGrid({
    required this.onNewSale,
    required this.onAddStock,
    required this.onRecordPayment,
    required this.onReports,
  });

  final VoidCallback onNewSale;
  final VoidCallback onAddStock;
  final VoidCallback onRecordPayment;
  final VoidCallback onReports;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: QuickActionButton(
                  icon: Icons.point_of_sale_rounded,
                  label: 'New Sale',
                  onTap: onNewSale,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: QuickActionButton(
                  icon: Icons.add_box_outlined,
                  label: 'Add Stock',
                  onTap: onAddStock,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: QuickActionButton(
                  icon: Icons.payments_outlined,
                  label: 'Record Payment',
                  onTap: onRecordPayment,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: QuickActionButton(
                  icon: Icons.bar_chart_rounded,
                  label: 'Reports',
                  onTap: onReports,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RecentTransactionRow extends StatelessWidget {
  const _RecentTransactionRow({required this.item, required this.onTap});

  final RecentTransactionItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (String pillLabel, StatusKind pillKind) = switch (item.status) {
      'paid' => ('Paid', StatusKind.paid),
      'overdue' => ('Overdue', StatusKind.overdue),
      'voided' => ('Voided', StatusKind.voided),
      _ => ('Partial', StatusKind.partial),
    };

    return SectionCard(
      onTap: onTap,
      child: Row(
        children: [
          CustomerAvatar(photoUrl: item.customerPhotoUrl, radius: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat('MMM d, yyyy').format(item.date),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatPeso(item.totalCentavos),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                'Balance ${formatPeso(item.balanceCentavos)}',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
              StatusPill(pillLabel, status: pillKind),
            ],
          ),
        ],
      ),
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton({required this.greeting, required this.dateText});

  final String greeting;
  final String dateText;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.page),
      children: [
        _GreetingLine(greeting: greeting, dateText: dateText),
        const SizedBox(height: AppSpacing.md),
        const SkeletonBox(height: 210, radius: AppSpacing.radiusMd),
        const SizedBox(height: AppSpacing.md),
        const Row(
          children: [
            Expanded(
              child: SkeletonBox(height: 60, radius: AppSpacing.radiusMd),
            ),
            SizedBox(width: AppSpacing.md),
            Expanded(
              child: SkeletonBox(height: 60, radius: AppSpacing.radiusMd),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        const Row(
          children: [
            Expanded(
              child: SkeletonBox(height: 60, radius: AppSpacing.radiusMd),
            ),
            SizedBox(width: AppSpacing.md),
            Expanded(
              child: SkeletonBox(height: 60, radius: AppSpacing.radiusMd),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        const SkeletonBox(width: 140, height: 18),
        const SizedBox(height: AppSpacing.sm),
        const SkeletonBox(height: 110, radius: AppSpacing.radiusMd),
        const SizedBox(height: AppSpacing.md),
        const SkeletonBox(width: 130, height: 18),
        const SizedBox(height: AppSpacing.sm),
        const Row(
          children: [
            SkeletonBox(width: 172, height: 112, radius: AppSpacing.radiusMd),
            SizedBox(width: AppSpacing.md),
            SkeletonBox(width: 172, height: 112, radius: AppSpacing.radiusMd),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        const SkeletonBox(width: 160, height: 18),
        const SizedBox(height: AppSpacing.sm),
        const SkeletonBox(height: 76, radius: AppSpacing.radiusMd),
        const SizedBox(height: AppSpacing.md),
        const SkeletonBox(height: 76, radius: AppSpacing.radiusMd),
      ],
    );
  }
}
