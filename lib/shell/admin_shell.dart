import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../pages/catalog_pages.dart';
import '../pages/commerce_pages.dart';
import '../pages/insights_pages.dart';
import '../pages/overview_page.dart';
import '../pages/announcements_page.dart';
import '../pages/delivery_rates_page.dart';
import '../pages/discounts_page.dart';
import '../pages/support_messages_page.dart';
import '../theme.dart';
import '../widgets/shared.dart';

class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    this.authClient,
    required this.displayName,
    required this.dark,
    required this.onThemeChanged,
    required this.onLogout,
    this.palette = AppThemePalette.ocean,
    this.onPaletteChanged,
  });
  final SupabaseClient? authClient;
  final String displayName;
  final bool dark;
  final ValueChanged<bool> onThemeChanged;
  final VoidCallback onLogout;
  final AppThemePalette palette;
  final ValueChanged<AppThemePalette>? onPaletteChanged;
  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  static const _expandedSidebarWidth = 248.0;
  static const _collapsedSidebarWidth = 84.0;

  int selected = 0;
  bool _sidebarCollapsed = false;
  DateTime? calendarDate;
  late final NotificationReadStore _notificationReadStore;
  StreamSubscription<List<Map<String, dynamic>>>? _ordersSubscription;
  List<Map<String, dynamic>> _orders = [];
  final Set<String> _readOrderIds = {};
  int _unreadOrderCount = 0;
  bool _ordersLoaded = false;
  bool _readStateLoaded = false;
  bool _initialOrderBaselinePending = false;
  bool _initialOrderBaselineInProgress = false;

  @override
  void initState() {
    super.initState();
    _notificationReadStore = NotificationReadStore(
      client: widget.authClient,
      userId: widget.authClient?.auth.currentUser?.id,
    );
    unawaited(_initializeOrderReadState());
    final client = widget.authClient;
    if (client != null) {
      _ordersSubscription = client
          .from('orders')
          .stream(primaryKey: ['id'])
          .listen(
            _onOrdersChanged,
            onError: (Object error, StackTrace stackTrace) {
              debugPrint('Unable to update unread order count: $error');
            },
          );
    }
  }

  @override
  void dispose() {
    _ordersSubscription?.cancel();
    super.dispose();
  }

  Future<void> _confirmLogout() async {
    final colors = Theme.of(context).colorScheme;
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 30, 28, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(
                    Icons.logout_rounded,
                    color: colors.error,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Sign out?',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  'You will be signed out of your administrator account. '
                  'You can sign back in at any time.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 26),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.error,
                          foregroundColor: colors.onError,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text('Sign out'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (shouldLogout == true && mounted) widget.onLogout();
  }

  void _onOrdersChanged(List<Map<String, dynamic>> orders) {
    if (!mounted) return;
    setState(() {
      _orders = orders;
      _ordersLoaded = true;
      _updateUnreadOrderCount();
    });
    _ensureInitialOrderBaseline();
  }

  Future<void> _initializeOrderReadState() async {
    final readIds = await _notificationReadStore.load();
    final needsBaseline = await _notificationReadStore
        .needsInitialOrderBaseline();
    if (!mounted) return;
    setState(() {
      _readOrderIds
        ..clear()
        ..addAll(readIds);
      _readStateLoaded = true;
      _initialOrderBaselinePending = needsBaseline;
      _updateUnreadOrderCount();
    });
    _ensureInitialOrderBaseline();
  }

  Future<void> _refreshOrderReadState() async {
    final readIds = await _notificationReadStore.load();
    if (!mounted) return;
    setState(() {
      _readOrderIds
        ..clear()
        ..addAll(readIds);
      _updateUnreadOrderCount();
    });
  }

  void _ensureInitialOrderBaseline() {
    if (!_readStateLoaded ||
        !_ordersLoaded ||
        !_initialOrderBaselinePending ||
        _initialOrderBaselineInProgress) {
      return;
    }
    _initialOrderBaselineInProgress = true;
    final orderIds = _orders.map((order) => order['id'].toString()).toSet();
    unawaited(_completeInitialOrderBaseline(orderIds));
  }

  Future<void> _completeInitialOrderBaseline(Set<String> orderIds) async {
    try {
      await _notificationReadStore.completeInitialOrderBaseline(orderIds);
      if (!mounted) return;
      setState(() {
        _readOrderIds.addAll(orderIds);
        _initialOrderBaselinePending = false;
        _initialOrderBaselineInProgress = false;
        _updateUnreadOrderCount();
      });
    } catch (error) {
      debugPrint(
        'Unable to establish initial order notification baseline: $error',
      );
      if (!mounted) return;
      setState(() => _initialOrderBaselineInProgress = false);
    }
  }

  void _updateUnreadOrderCount() {
    if (!_readStateLoaded || _initialOrderBaselinePending) {
      _unreadOrderCount = 0;
      return;
    }
    _unreadOrderCount = _orders
        .where((order) => !_readOrderIds.contains(order['id'].toString()))
        .length;
  }

  final names = const [
    'Overview',
    'Products',
    'Inventory',
    'Orders',
    'Customers',
    'Payments',
    'Reports',
    'Discounts',
    'Announcements',
    'Notifications',
    'Settings',
    'Delivery Fees',
    'Customer Messages',
  ];
  final icons = const [
    Icons.grid_view_rounded,
    Icons.inventory_2_outlined,
    Icons.warehouse_outlined,
    Icons.shopping_bag_outlined,
    Icons.people_outline,
    Icons.payments_outlined,
    Icons.bar_chart_rounded,
    Icons.sell_outlined,
    Icons.campaign_outlined,
    Icons.notifications_none,
    Icons.settings_outlined,
    Icons.local_shipping_outlined,
    Icons.forum_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 920;
    final bottomSelectedIndex = switch (selected) {
      0 => 0,
      1 => 1,
      3 => 2,
      _ => 3,
    };
    return Scaffold(
      appBar: wide
          ? null
          : AppBar(
              title: Text(
                names[selected],
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              actions: [
                TextButton(
                  onPressed: _pickCalendarDate,
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.onSurface,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(
                    _calendarLabel(context, compact: true),
                    maxLines: 1,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => setState(() => selected = 9),
                  tooltip: 'Notifications',
                  icon: Badge(
                    isLabelVisible: _unreadOrderCount > 0,
                    label: Text(
                      _unreadOrderCount > 99 ? '99+' : '$_unreadOrderCount',
                    ),
                    child: const Icon(Icons.notifications_none),
                  ),
                ),
              ],
            ),
      drawer: wide
          ? null
          : Drawer(
              child: NavigationPanel(
                displayName: widget.displayName,
                onSelect: _selectFromDrawer,
                selected: selected,
                names: names,
                icons: icons,
                unreadOrderCount: _unreadOrderCount,
                onLogout: _confirmLogout,
              ),
            ),
      body: Row(
        children: [
          if (wide)
            AnimatedContainer(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeInOutCubic,
              width: _sidebarCollapsed
                  ? _collapsedSidebarWidth
                  : _expandedSidebarWidth,
              child: NavigationPanel(
                displayName: widget.displayName,
                onSelect: (value) => setState(() => selected = value),
                selected: selected,
                names: names,
                icons: icons,
                unreadOrderCount: _unreadOrderCount,
                isCollapsed: _sidebarCollapsed,
                onToggleCollapse: () =>
                    setState(() => _sidebarCollapsed = !_sidebarCollapsed),
                onLogout: _confirmLogout,
              ),
            ),
          Expanded(
            child: Column(
              children: [
                if (wide)
                  Container(
                    height: 62,
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          Color.lerp(
                            Theme.of(context).colorScheme.surface,
                            Theme.of(context).colorScheme.primary,
                            Theme.of(context).brightness == Brightness.dark
                                ? .21
                                : .16,
                          )!,
                          Color.lerp(
                            Theme.of(context).colorScheme.surface,
                            Theme.of(context).colorScheme.secondary,
                            Theme.of(context).brightness == Brightness.dark
                                ? .13
                                : .105,
                          )!,
                        ],
                      ),
                      border: Border(
                        bottom: BorderSide(
                          color: Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: .14),
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(
                          'Store workspace',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: _pickCalendarDate,
                          style: TextButton.styleFrom(
                            foregroundColor: Theme.of(
                              context,
                            ).colorScheme.onSurface,
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.surface.withValues(alpha: .72),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: Theme.of(
                                  context,
                                ).colorScheme.outlineVariant,
                              ),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: Text(_calendarLabel(context)),
                        ),
                        const SizedBox(width: 12),
                        IconButton.filledTonal(
                          tooltip: 'Notifications',
                          onPressed: () => setState(() => selected = 9),
                          style: IconButton.styleFrom(
                            foregroundColor: Theme.of(
                              context,
                            ).colorScheme.primary,
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: .16),
                          ),
                          icon: Badge(
                            isLabelVisible: _unreadOrderCount > 0,
                            label: Text(
                              _unreadOrderCount > 99
                                  ? '99+'
                                  : '$_unreadOrderCount',
                            ),
                            child: const Icon(Icons.notifications_none),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: _currentPage(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: bottomSelectedIndex,
              onDestinationSelected: (value) => setState(
                () => selected = switch (value) {
                  0 => 0,
                  1 => 1,
                  2 => 3,
                  _ => 4,
                },
              ),
              destinations: [
                NavigationDestination(
                  icon: AnimatedScale(
                    scale: bottomSelectedIndex == 0 ? 1.16 : 1,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: const Icon(Icons.grid_view_rounded),
                  ),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: AnimatedScale(
                    scale: bottomSelectedIndex == 1 ? 1.16 : 1,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: const Icon(Icons.inventory_2_outlined),
                  ),
                  label: 'Products',
                ),
                NavigationDestination(
                  icon: AnimatedScale(
                    scale: bottomSelectedIndex == 2 ? 1.16 : 1,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: Badge(
                      isLabelVisible: _unreadOrderCount > 0,
                      label: Text(
                        _unreadOrderCount > 99 ? '99+' : '$_unreadOrderCount',
                      ),
                      child: const Icon(Icons.shopping_bag_outlined),
                    ),
                  ),
                  label: 'Orders',
                ),
                NavigationDestination(
                  icon: AnimatedScale(
                    scale: bottomSelectedIndex == 3 ? 1.16 : 1,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: const Icon(Icons.more_horiz),
                  ),
                  label: 'More',
                ),
              ],
            ),
    );
  }

  String _calendarLabel(BuildContext context, {bool compact = false}) {
    final date = calendarDate ?? DateTime.now();
    if (!compact) {
      return MaterialLocalizations.of(context).formatFullDate(date);
    }
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  Future<void> _pickCalendarDate() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: calendarDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (pickedDate == null || !mounted) return;
    setState(() => calendarDate = pickedDate);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Selected date: ${MaterialLocalizations.of(context).formatMediumDate(pickedDate)}',
          ),
        ),
      );
  }

  void _selectFromDrawer(int value) {
    setState(() => selected = value);
    Navigator.pop(context);
  }

  Widget _currentPage() {
    switch (selected) {
      case 1:
        return ProductsPage(authClient: widget.authClient);
      case 2:
        return InventoryPage(authClient: widget.authClient);
      case 3:
        return OrdersPage(authClient: widget.authClient);
      case 4:
        return CustomersPage(authClient: widget.authClient);
      case 5:
        return PaymentsPage(authClient: widget.authClient);
      case 6:
        return ReportsPage(authClient: widget.authClient);
      case 7:
        return DiscountsPage(authClient: widget.authClient);
      case 8:
        return AnnouncementsPage(authClient: widget.authClient);
      case 9:
        return NotificationsPage(
          authClient: widget.authClient,
          onReadStateChanged: _refreshOrderReadState,
        );
      case 10:
        return SettingsPage(
          displayName: widget.displayName,
          dark: widget.dark,
          onThemeChanged: widget.onThemeChanged,
          palette: widget.palette,
          onPaletteChanged: widget.onPaletteChanged ?? (_) {},
          onLogout: _confirmLogout,
        );
      case 11:
        return DeliveryRatesPage(authClient: widget.authClient);
      case 12:
        return SupportMessagesPage(authClient: widget.authClient);
      default:
        return OverviewPage(
          displayName: widget.displayName,
          authClient: widget.authClient,
          onNavigate: (value) => setState(() => selected = value),
        );
    }
  }
}

class NavigationPanel extends StatelessWidget {
  const NavigationPanel({
    super.key,
    required this.displayName,
    required this.onSelect,
    required this.selected,
    required this.names,
    required this.icons,
    required this.unreadOrderCount,
    this.isCollapsed = false,
    this.onToggleCollapse,
    required this.onLogout,
  });
  final String displayName;
  final ValueChanged<int> onSelect;
  final int selected;
  final List<String> names;
  final List<IconData> icons;
  final int unreadOrderCount;
  final bool isCollapsed;
  final VoidCallback? onToggleCollapse;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primary,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(colors.primary, Colors.white, .24)!,
              Color.lerp(colors.primary, Colors.white, .10)!,
              colors.primary,
              Color.lerp(colors.primary, Colors.black, .26)!,
            ],
            stops: const [0, .2, .58, 1],
          ),
        ),
        child: ClipRect(
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 150,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          colors.onPrimary.withValues(alpha: .12),
                          colors.onPrimary.withValues(alpha: .035),
                          Colors.transparent,
                        ],
                        stops: const [0, .18, 1],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 26,
                right: -112,
                child: _SidebarGlow(
                  size: 260,
                  color: colors.secondary.withValues(alpha: .09),
                ),
              ),
              Positioned(
                left: -115,
                bottom: 104,
                child: _SidebarGlow(
                  size: 210,
                  color: colors.tertiary.withValues(alpha: .07),
                ),
              ),
              Positioned(
                right: -34,
                bottom: 84,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: .055,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.home_work_rounded,
                          size: 112,
                          color: colors.onPrimary,
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.kitchen_outlined,
                              size: 36,
                              color: colors.onPrimary,
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.local_laundry_service_outlined,
                              size: 36,
                              color: colors.onPrimary,
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.ac_unit_rounded,
                              size: 32,
                              color: colors.onPrimary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'HOME APPLIANCES',
                          style: TextStyle(
                            color: colors.onPrimary,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              AnimatedPadding(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeInOutCubic,
                padding: EdgeInsets.fromLTRB(
                  isCollapsed ? 8 : 16,
                  28,
                  isCollapsed ? 38 : 40,
                  18,
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.only(
                        left: isCollapsed ? 0 : 4,
                        right: isCollapsed ? 0 : 4,
                        bottom: isCollapsed ? 20 : 28,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 260),
                              switchInCurve: Curves.easeOut,
                              switchOutCurve: Curves.easeIn,
                              child: isCollapsed
                                  ? const BrandMark(
                                      key: ValueKey('collapsed-brand-mark'),
                                      alignment: Alignment.center,
                                      showBrandName: false,
                                    )
                                  : const BrandMark(
                                      key: ValueKey('expanded-brand-mark'),
                                      alignment: Alignment.centerLeft,
                                      horizontal: true,
                                      horizontalSize: 36,
                                      showWorkspaceLabel: true,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      height: isCollapsed ? 0 : 16,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 180),
                        opacity: isCollapsed ? 0 : 1,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'WORKSPACE',
                            style: TextStyle(
                              color: colors.onPrimary.withValues(alpha: .55),
                              fontSize: 11,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          for (var index = 0; index < names.length; index++)
                            if (index != 8)
                              AnimatedScale(
                                scale: selected == index ? 1.025 : 1,
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutBack,
                                child: Tooltip(
                                  message: isCollapsed ? names[index] : '',
                                  child: ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: isCollapsed ? 8 : 12,
                                    ),
                                    minLeadingWidth: isCollapsed ? 0 : 40,
                                    horizontalTitleGap: isCollapsed ? 0 : 16,
                                    selected: selected == index,
                                    selectedTileColor: colors.onPrimary
                                        .withValues(alpha: .16),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      side: selected == index
                                          ? BorderSide(
                                              color: colors.onPrimary
                                                  .withValues(alpha: .08),
                                            )
                                          : BorderSide.none,
                                    ),
                                    leading: isCollapsed
                                        ? null
                                        : Icon(
                                            icons[index],
                                            size: 20,
                                            color: selected == index
                                                ? colors.onPrimary
                                                : colors.onPrimary.withValues(
                                                    alpha: .72,
                                                  ),
                                          ),
                                    title: AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 220,
                                      ),
                                      switchInCurve: Curves.easeOut,
                                      switchOutCurve: Curves.easeIn,
                                      child: isCollapsed
                                          ? Center(
                                              key: ValueKey('icon-$index'),
                                              child:
                                                  index == 3 &&
                                                      unreadOrderCount > 0
                                                  ? Badge(
                                                      label: Text(
                                                        unreadOrderCount > 99
                                                            ? '99+'
                                                            : '$unreadOrderCount',
                                                      ),
                                                      child: Icon(
                                                        icons[index],
                                                        size: 20,
                                                        color: selected == index
                                                            ? colors.onPrimary
                                                            : colors.onPrimary
                                                                  .withValues(
                                                                    alpha: .72,
                                                                  ),
                                                      ),
                                                    )
                                                  : Icon(
                                                      icons[index],
                                                      size: 20,
                                                      color: selected == index
                                                          ? colors.onPrimary
                                                          : colors.onPrimary
                                                                .withValues(
                                                                  alpha: .72,
                                                                ),
                                                    ),
                                            )
                                          : Row(
                                              key: ValueKey('label-$index'),
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    names[index],
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: colors.onPrimary
                                                          .withValues(
                                                            alpha:
                                                                selected ==
                                                                    index
                                                                ? 1
                                                                : .76,
                                                          ),
                                                      fontWeight:
                                                          selected == index
                                                          ? FontWeight.w800
                                                          : FontWeight.w500,
                                                    ),
                                                  ),
                                                ),
                                                if (index == 3 &&
                                                    unreadOrderCount > 0)
                                                  _UnreadOrderBadge(
                                                    count: unreadOrderCount,
                                                  ),
                                              ],
                                            ),
                                    ),
                                    onTap: () => onSelect(index),
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                    Tooltip(
                      message: isCollapsed ? '$displayName · Logout' : '',
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: isCollapsed
                            ? Column(
                                key: const ValueKey('collapsed-profile'),
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(
                                    radius: 17,
                                    backgroundColor: colors.secondary,
                                    child: Text(
                                      _initials,
                                      style: TextStyle(
                                        color: colors.onSecondary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Log out',
                                    onPressed: onLogout,
                                    visualDensity: VisualDensity.compact,
                                    icon: Icon(
                                      Icons.logout,
                                      color: colors.onPrimary.withValues(
                                        alpha: .65,
                                      ),
                                      size: 18,
                                    ),
                                  ),
                                ],
                              )
                            : ListTile(
                                key: const ValueKey('expanded-profile'),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                leading: CircleAvatar(
                                  radius: 17,
                                  backgroundColor: colors.secondary,
                                  child: Text(
                                    _initials,
                                    style: TextStyle(
                                      color: colors.onSecondary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  displayName,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: colors.onPrimary,
                                    fontSize: 13,
                                  ),
                                ),
                                subtitle: Text(
                                  'Administrator',
                                  style: TextStyle(
                                    color: colors.onPrimary.withValues(
                                      alpha: .65,
                                    ),
                                    fontSize: 11,
                                  ),
                                ),
                                trailing: IconButton(
                                  tooltip: 'Log out',
                                  onPressed: onLogout,
                                  icon: Icon(
                                    Icons.logout,
                                    color: colors.onPrimary.withValues(
                                      alpha: .65,
                                    ),
                                    size: 18,
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              if (onToggleCollapse != null)
                Positioned(
                  right: 4,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: IconButton(
                      tooltip: isCollapsed
                          ? 'Expand sidebar'
                          : 'Collapse sidebar',
                      visualDensity: VisualDensity.compact,
                      onPressed: onToggleCollapse,
                      style: IconButton.styleFrom(
                        foregroundColor: colors.onPrimary,
                        backgroundColor: colors.onPrimary.withValues(
                          alpha: .12,
                        ),
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(30, 36),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: AnimatedRotation(
                        turns: isCollapsed ? .5 : 0,
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeInOutCubic,
                        child: const Icon(Icons.chevron_left_rounded, size: 19),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String get _initials => displayName
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .take(2)
      .map((part) => part[0].toUpperCase())
      .join();
}

class _UnreadOrderBadge extends StatelessWidget {
  const _UnreadOrderBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: colors.error,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: colors.onError,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _SidebarGlow extends StatelessWidget {
  const _SidebarGlow({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
    ),
  );
}
