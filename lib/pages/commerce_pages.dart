import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'catalog_pages.dart';
import '../theme.dart';
import '../widgets/bouncy_card.dart';
import '../widgets/shared.dart';

enum _OrderFilter { all, awaitingPayment, paid, delivered, cancelled }

enum _OrderPeriod { day, week, month, year }

class _CommerceDropdownOption<T> {
  const _CommerceDropdownOption(this.value, this.label, this.icon);

  final T value;
  final String label;
  final IconData icon;
}

class _CommerceFilterDropdown<T> extends StatelessWidget {
  const _CommerceFilterDropdown({
    required this.value,
    required this.label,
    required this.leadingIcon,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final String label;
  final IconData leadingIcon;
  final List<_CommerceDropdownOption<T>> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      icon: const Icon(Icons.keyboard_arrow_down_rounded),
      borderRadius: BorderRadius.circular(16),
      dropdownColor: colors.surface,
      elevation: 8,
      menuMaxHeight: 320,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(leadingIcon),
        filled: true,
        fillColor: colors.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
      selectedItemBuilder: (context) => [
        for (final option in options)
          Row(
            children: [
              Icon(option.icon, size: 18, color: colors.primary),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  option.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
      ],
      items: [
        for (final option in options)
          DropdownMenuItem<T>(
            value: option.value,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              decoration: BoxDecoration(
                color: option.value == value
                    ? colors.primary.withValues(alpha: .09)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: .09),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(option.icon, size: 17, color: colors.primary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      option.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontWeight: option.value == value
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (option.value == value) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.check_rounded, size: 18, color: colors.primary),
                  ],
                ],
              ),
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key, this.authClient});
  final SupabaseClient? authClient;
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  static const statuses = [
    'Pending',
    'Processing',
    'Shipped',
    'Out for Delivery',
    'Delivered',
    'Cancelled',
  ];
  _OrderPeriod selectedPeriod = _OrderPeriod.day;
  DateTime selectedDate = DateTime.now();
  String searchQuery = '';
  _OrderFilter selectedOrderFilter = _OrderFilter.all;
  final Map<String, Future<Map<String, dynamic>?>> _productCache = {};
  final Map<String, Future<Map<String, dynamic>?>> _addressCache = {};
  final Map<String, Future<List<Map<String, dynamic>>>> _orderItemsCache = {};
  final Map<String, Future<String?>> _orderPreviewImageCache = {};

  Future<Map<String, dynamic>?> _loadProduct(String productId) {
    return _productCache.putIfAbsent(productId, () async {
      return await widget.authClient!
          .from('products')
          .select()
          .eq('id', productId)
          .maybeSingle();
    });
  }

  Future<List<Map<String, dynamic>>> _loadOrderItems(String orderId) {
    return _orderItemsCache.putIfAbsent(orderId, () async {
      final rows = await widget.authClient!
          .from('orders_item')
          .select()
          .eq('order_id', orderId);
      return List<Map<String, dynamic>>.from(rows);
    });
  }

  Future<String?> _loadOrderPreviewImage(OrderRecord order) {
    return _orderPreviewImageCache.putIfAbsent(order.orderId, () async {
      return resolveOrderPreviewImage(
        itemsFuture: _loadOrderItems(order.orderId),
        productLoader: _loadProduct,
        fallbackImage: order.imageUrl,
      );
    });
  }

  Future<Map<String, dynamic>?> _loadShippingAddress(String addressId) {
    return _addressCache.putIfAbsent(addressId, () async {
      try {
        return await widget.authClient!
            .from('customer_address')
            .select()
            .eq('id', addressId)
            .maybeSingle();
      } catch (_) {
        return null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.authClient == null) {
      return const PageFrame(
        title: 'Orders',
        subtitle: 'Track fulfillment from preparation to delivery.',
        child: _EmptyOrders(),
      );
    }
    final stream = widget.authClient!
        .from('orders')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false);
    return PageFrame(
      title: 'Orders',
      subtitle: 'Track fulfillment from preparation to delivery in real time.',
      child: StreamBuilder<List<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return _OrdersMessage(
              'Unable to load orders. Check the orders table and realtime settings.',
            );
          if (!snapshot.hasData)
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(),
              ),
            );
          final periodOrders = snapshot.data!
              .map(OrderRecord.fromMap)
              .where(_inSelectedOrderPeriod)
              .toList();
          final query = searchQuery.trim().toLowerCase();
          final orders = periodOrders.where((order) {
            final matchesFilter = switch (selectedOrderFilter) {
              _OrderFilter.all => true,
              _OrderFilter.awaitingPayment =>
                !order.isPaid && !order.isCancelled,
              _OrderFilter.paid => order.isPaid,
              _OrderFilter.delivered =>
                _normalizedStatus(order.status) == 'Delivered',
              _OrderFilter.cancelled =>
                _normalizedStatus(order.status) == 'Cancelled',
            };
            final matchesSearch =
                query.isEmpty ||
                order.orderId.toLowerCase().contains(query) ||
                order.customerName.toLowerCase().contains(query) ||
                order.model.toLowerCase().contains(query);
            return matchesFilter && matchesSearch;
          }).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ordersToolbar(context),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 1000
                      ? 5
                      : constraints.maxWidth >= 640
                      ? 3
                      : constraints.maxWidth >= 390
                      ? 2
                      : 1;
                  const spacing = 10.0;
                  final width =
                      (constraints.maxWidth - spacing * (columns - 1)) /
                      columns;
                  final stats = [
                    _OrderStat(
                      label: switch (selectedPeriod) {
                        _OrderPeriod.day => 'Orders this day',
                        _OrderPeriod.week => 'Orders this week',
                        _OrderPeriod.month => 'Orders this month',
                        _OrderPeriod.year => 'Orders this year',
                      },
                      value: '${periodOrders.length}',
                      icon: Icons.receipt_long_outlined,
                      color: Theme.of(context).colorScheme.primary,
                      isSelected: selectedOrderFilter == _OrderFilter.all,
                      onTap: () => setState(
                        () => selectedOrderFilter = _OrderFilter.all,
                      ),
                    ),
                    _OrderStat(
                      label: 'Awaiting payment',
                      value:
                          '${periodOrders.where((order) => !order.isPaid && !order.isCancelled).length}',
                      icon: Icons.pending_actions_outlined,
                      color: const Color(0xFFB06B16),
                      isSelected:
                          selectedOrderFilter == _OrderFilter.awaitingPayment,
                      onTap: () => setState(
                        () =>
                            selectedOrderFilter = _OrderFilter.awaitingPayment,
                      ),
                    ),
                    _OrderStat(
                      label: 'Paid orders',
                      value:
                          '${periodOrders.where((order) => order.isPaid).length}',
                      icon: Icons.payments_outlined,
                      color: const Color(0xFF0E796D),
                      isSelected: selectedOrderFilter == _OrderFilter.paid,
                      onTap: () => setState(
                        () => selectedOrderFilter = _OrderFilter.paid,
                      ),
                    ),
                    _OrderStat(
                      label: 'Delivered',
                      value:
                          '${periodOrders.where((order) => _normalizedStatus(order.status) == 'Delivered').length}',
                      icon: Icons.task_alt_outlined,
                      color: const Color(0xFF0E796D),
                      isSelected: selectedOrderFilter == _OrderFilter.delivered,
                      onTap: () => setState(
                        () => selectedOrderFilter = _OrderFilter.delivered,
                      ),
                    ),
                    _OrderStat(
                      label: 'Cancelled',
                      value:
                          '${periodOrders.where((order) => _normalizedStatus(order.status) == 'Cancelled').length}',
                      icon: Icons.cancel_outlined,
                      color: const Color(0xFFB95037),
                      isSelected: selectedOrderFilter == _OrderFilter.cancelled,
                      onTap: () => setState(
                        () => selectedOrderFilter = _OrderFilter.cancelled,
                      ),
                    ),
                  ];
                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      for (final stat in stats)
                        SizedBox(width: width, child: stat),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              if (orders.isEmpty)
                const _EmptyOrders()
              else
                _orderRegisterHeader(context, orders.length),
              ...orders.asMap().entries.map(
                (entry) => _OrderCard(
                  order: entry.value,
                  orderItemsFuture: _loadOrderItems(entry.value.orderId),
                  previewImageFuture: _loadOrderPreviewImage(entry.value),
                  productLoader: _loadProduct,
                  addressFuture: entry.value.shippingAddressId == null
                      ? null
                      : _loadShippingAddress(entry.value.shippingAddressId!),
                  onStatusChanged: _updateStatus,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _ordersToolbar(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final search = TextField(
        onChanged: (value) => setState(() => searchQuery = value),
        decoration: InputDecoration(
          hintText: 'Search order, customer, or appliance',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: searchQuery.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () => setState(() => searchQuery = ''),
                  icon: const Icon(Icons.close),
                ),
        ),
      );
      final status = _CommerceFilterDropdown<_OrderFilter>(
        value: selectedOrderFilter,
        label: 'Order status',
        leadingIcon: Icons.filter_list_rounded,
        options: [
          for (final filter in _OrderFilter.values)
            _CommerceDropdownOption(
              filter,
              _orderFilterLabel(filter),
              switch (filter) {
                _OrderFilter.all => Icons.list_alt_rounded,
                _OrderFilter.awaitingPayment => Icons.schedule_rounded,
                _OrderFilter.paid => Icons.check_circle_outline_rounded,
                _OrderFilter.delivered => Icons.local_shipping_outlined,
                _OrderFilter.cancelled => Icons.cancel_outlined,
              },
            ),
        ],
        onChanged: (value) {
          if (value != null) setState(() => selectedOrderFilter = value);
        },
      );
      if (constraints.maxWidth >= 1050) {
        return Row(
          children: [
            Expanded(flex: 5, child: search),
            const SizedBox(width: 12),
            Expanded(flex: 5, child: _orderDateNavigator(context)),
            const SizedBox(width: 12),
            SizedBox(width: 190, child: status),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          search,
          const SizedBox(height: 10),
          _orderDateNavigator(context),
          const SizedBox(height: 10),
          status,
        ],
      );
    },
  );

  Widget _orderDateNavigator(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final periods = const [
      (_OrderPeriod.day, 'Day', Icons.today_outlined),
      (_OrderPeriod.week, 'Week', Icons.view_week_outlined),
      (_OrderPeriod.month, 'Month', Icons.calendar_month_outlined),
      (_OrderPeriod.year, 'Year', Icons.event_note_outlined),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 440;
        final navigation = Row(
          children: [
            _dateNavigationButton(
              context,
              tooltip: 'Previous ${_orderPeriodLabel.toLowerCase()}',
              icon: Icons.chevron_left_rounded,
              onPressed: () => _moveOrderDate(-1),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Center(
                child: TextButton(
                  onPressed: _pickOrderDate,
                  style: TextButton.styleFrom(
                    foregroundColor: colors.onSurface,
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(
                    _orderDateLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            _dateNavigationButton(
              context,
              tooltip: 'Next ${_orderPeriodLabel.toLowerCase()}',
              icon: Icons.chevron_right_rounded,
              onPressed: () => _moveOrderDate(1),
            ),
          ],
        );
        final periodButtons = Row(
          children: [
            for (var index = 0; index < periods.length; index++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: index == 0 ? 0 : 4),
                  child: _orderPeriodButton(
                    context,
                    period: periods[index].$1,
                    label: periods[index].$2,
                    icon: periods[index].$3,
                  ),
                ),
              ),
          ],
        );

        return Container(
          constraints: BoxConstraints(minHeight: compact ? 94 : 58),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow.withValues(alpha: .55),
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(14),
          ),
          child: compact
              ? Column(
                  children: [
                    SizedBox(height: 40, child: navigation),
                    const SizedBox(height: 4),
                    SizedBox(height: 40, child: periodButtons),
                  ],
                )
              : Row(
                  children: [
                    Expanded(flex: 5, child: navigation),
                    const SizedBox(width: 8),
                    Expanded(flex: 6, child: periodButtons),
                  ],
                ),
        );
      },
    );
  }

  Widget _dateNavigationButton(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.primary,
        backgroundColor: Theme.of(
          context,
        ).colorScheme.primary.withValues(alpha: .08),
        minimumSize: const Size(38, 38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
    );
  }

  Widget _orderPeriodButton(
    BuildContext context, {
    required _OrderPeriod period,
    required String label,
    required IconData icon,
  }) {
    final colors = Theme.of(context).colorScheme;
    final isSelected = selectedPeriod == period;
    return Tooltip(
      message: label,
      child: Material(
        color: isSelected
            ? colors.primary.withValues(alpha: .12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () => setState(() => selectedPeriod = period),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: isSelected
                    ? colors.primary.withValues(alpha: .24)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: isSelected ? colors.primary : colors.onSurface,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isSelected ? colors.primary : colors.onSurface,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _moveOrderDate(int amount) {
    setState(() {
      selectedDate = switch (selectedPeriod) {
        _OrderPeriod.day => DateTime(
          selectedDate.year,
          selectedDate.month,
          selectedDate.day + amount,
        ),
        _OrderPeriod.week => DateTime(
          selectedDate.year,
          selectedDate.month,
          selectedDate.day + (7 * amount),
        ),
        _OrderPeriod.month => DateTime(
          selectedDate.year,
          selectedDate.month + amount,
          1,
        ),
        _OrderPeriod.year => DateTime(selectedDate.year + amount),
      };
    });
  }

  Future<void> _pickOrderDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date != null && mounted) {
      setState(() => selectedDate = date);
    }
  }

  Widget _orderRegisterHeader(BuildContext context, int orderCount) {
    final colors = Theme.of(context).colorScheme;
    const leftInset = 58.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 780) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
            child: Text(
              'Order register · $orderCount',
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          );
        }
        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.fromLTRB(leftInset, 13, 22, 11),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: _registerHeading(context, 'ORDER / PRODUCT'),
              ),
              Expanded(flex: 2, child: _registerHeading(context, 'CUSTOMER')),
              Expanded(child: _registerHeading(context, 'TOTAL')),
              Expanded(child: _registerHeading(context, 'PAYMENT')),
              Expanded(child: _registerHeading(context, 'DATE')),
              Expanded(child: _registerHeading(context, 'STATUS')),
              const SizedBox(width: 4),
              Icon(Icons.keyboard_arrow_down, color: colors.onSurfaceVariant),
            ],
          ),
        );
      },
    );
  }

  Widget _registerHeading(BuildContext context, String label) => Text(
    label,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontSize: 9,
      fontWeight: FontWeight.w800,
      letterSpacing: .45,
    ),
  );

  Future<void> _updateStatus(OrderRecord order, String status) async {
    if (!order.isPaid ||
        _normalizedStatus(order.status) == _normalizedStatus(status) ||
        _normalizedStatus(status) == 'Cancelled' ||
        (_normalizedStatus(order.status) == 'Delivered' &&
            _normalizedStatus(status) != 'Delivered')) {
      return;
    }
    try {
      await widget.authClient!
          .from('orders')
          .update({'status': status.toLowerCase()})
          .eq('id', order.id);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to update order status: $error')),
        );
      }
      return;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            order.userId == null || order.userId!.isEmpty
                ? 'Order status updated. This order has no customer account to notify.'
                : 'Order status updated. The customer will be notified.',
          ),
        ),
      );
    }
  }

  bool _inSelectedOrderPeriod(OrderRecord order) {
    final date = order.createdAt;
    if (date == null) return false;
    final start = _orderPeriodStart;
    final end = switch (selectedPeriod) {
      _OrderPeriod.day => start.add(const Duration(days: 1)),
      _OrderPeriod.week => start.add(const Duration(days: 7)),
      _OrderPeriod.month => DateTime(start.year, start.month + 1),
      _OrderPeriod.year => DateTime(start.year + 1),
    };
    return !date.isBefore(start) && date.isBefore(end);
  }

  DateTime get _orderPeriodStart => switch (selectedPeriod) {
    _OrderPeriod.day => DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    ),
    _OrderPeriod.week => DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    ).subtract(Duration(days: selectedDate.weekday - 1)),
    _OrderPeriod.month => DateTime(selectedDate.year, selectedDate.month),
    _OrderPeriod.year => DateTime(selectedDate.year),
  };

  String get _orderPeriodLabel => switch (selectedPeriod) {
    _OrderPeriod.day => 'day',
    _OrderPeriod.week => 'week',
    _OrderPeriod.month => 'month',
    _OrderPeriod.year => 'year',
  };

  String get _orderDateLabel {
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
    if (selectedPeriod == _OrderPeriod.day) {
      return '${months[selectedDate.month - 1]} ${selectedDate.day}, ${selectedDate.year}';
    }
    if (selectedPeriod == _OrderPeriod.month) {
      return '${months[selectedDate.month - 1]} ${selectedDate.year}';
    }
    if (selectedPeriod == _OrderPeriod.year) return '${selectedDate.year}';
    final end = _orderPeriodStart.add(const Duration(days: 6));
    final startLabel =
        '${months[_orderPeriodStart.month - 1]} ${_orderPeriodStart.day}';
    final endLabel = '${months[end.month - 1]} ${end.day}';
    if (_orderPeriodStart.year != end.year) {
      return '$startLabel, ${_orderPeriodStart.year} - $endLabel, ${end.year}';
    }
    if (_orderPeriodStart.month == end.month) {
      return '$startLabel - ${end.day}, ${end.year}';
    }
    return '$startLabel - $endLabel, ${end.year}';
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.order,
    required this.onStatusChanged,
    required this.orderItemsFuture,
    required this.previewImageFuture,
    required this.productLoader,
    this.addressFuture,
  });
  final OrderRecord order;
  final Future<void> Function(OrderRecord, String) onStatusChanged;
  final Future<List<Map<String, dynamic>>> orderItemsFuture;
  final Future<String?> previewImageFuture;
  final Future<Map<String, dynamic>?> Function(String) productLoader;
  final Future<Map<String, dynamic>?>? addressFuture;

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: addressFuture,
    builder: (context, snapshot) {
      final shippingAddress = order.shippingAddress != 'Not provided'
          ? order.shippingAddress
          : snapshot.data != null
          ? _shippingAddress(snapshot.data!)
          : snapshot.connectionState == ConnectionState.waiting
          ? 'Loading address…'
          : order.shippingAddress;
      final model = order.model.isEmpty ? 'Order appliances' : order.model;
      return FutureBuilder<String?>(
        future: previewImageFuture,
        builder: (context, imageSnapshot) => _buildCard(
          context,
          model,
          shippingAddress,
          imageSnapshot.data ?? order.imageUrl,
        ),
      );
    },
  );

  Widget _buildCard(
    BuildContext context,
    String model,
    String shippingAddress,
    String? imageUrl,
  ) {
    final statusColor = _statusColor(order.status, context);
    final isDelivered = _normalizedStatus(order.status) == 'Delivered';
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 780;
        return BouncyCard(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 7),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: colors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 14),
            childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: ProductImage(
                image: imageUrl ?? '',
                width: 44,
                height: 44,
                fit: BoxFit.contain,
              ),
            ),
            title: wide
                ? Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '#${order.orderId}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.primary,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              model,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          order.customerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '₱${order.price.toStringAsFixed(2)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Expanded(
                        child: _StatusBadge(
                          label: order.paymentStatus,
                          color: _paymentColor(order.paymentStatus),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          _orderDateLabel(order.createdAt),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      Expanded(
                        child: _StatusBadge(
                          label: order.status,
                          color: statusColor,
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '#${order.orderId} · $model',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        order.customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
            trailing: wide
                ? const Icon(Icons.keyboard_arrow_down_rounded)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '₱${order.price.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          _StatusBadge(
                            label: order.paymentStatus,
                            color: _paymentColor(order.paymentStatus),
                          ),
                          const SizedBox(height: 3),
                          _StatusBadge(label: order.status, color: statusColor),
                        ],
                      ),
                      const SizedBox(width: 5),
                      const Icon(Icons.keyboard_arrow_down_rounded),
                    ],
                  ),
            children: [
              OrderItemsSection(
                itemsFuture: orderItemsFuture,
                productLoader: productLoader,
              ),
              const SizedBox(height: 16),
              _orderDetailsFields(context, shippingAddress: shippingAddress),
              const SizedBox(height: 16),
              _OrderStatusControl(
                order: order,
                isDelivered: isDelivered,
                onStatusChanged: onStatusChanged,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _orderDetailsFields(
    BuildContext context, {
    required String shippingAddress,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1100
            ? 4
            : constraints.maxWidth >= 650
            ? 3
            : 2;
        const spacing = 20.0;
        final fieldWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        final addressWidth = columns >= 3
            ? fieldWidth * 2 + spacing
            : constraints.maxWidth;

        return Wrap(
          spacing: spacing,
          runSpacing: 16,
          children: [
            _OrderField(
              label: 'Delivery fee',
              value: '₱${order.deliveryFee.toStringAsFixed(2)}',
              width: fieldWidth,
            ),
            _OrderField(
              label: 'Shipping address',
              value: shippingAddress,
              width: addressWidth,
              maxLines: 3,
            ),
            _OrderField(
              label: 'Placed',
              value: _orderDateLabel(order.createdAt),
              width: fieldWidth,
            ),
          ],
        );
      },
    );
  }
}

class _OrderStatusControl extends StatelessWidget {
  const _OrderStatusControl({
    required this.order,
    required this.isDelivered,
    required this.onStatusChanged,
  });

  final OrderRecord order;
  final bool isDelivered;
  final Future<void> Function(OrderRecord, String) onStatusChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final status = _normalizedStatus(order.status);
    final statusColor = _statusColor(status, context);
    final canChange = order.isPaid && !isDelivered;
    final statuses = canChange ? _availableStatuses(status) : [status];
    final progress = switch (status) {
      'Processing' => 1,
      'Shipped' => 2,
      'Out for Delivery' => 3,
      'Delivered' => 4,
      _ => 0,
    };

    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .8)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 430;
          final summary = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      _statusIcon(status),
                      color: statusColor,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ORDER STATUS',
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .9,
                        ),
                      ),
                      const SizedBox(height: 2),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, .12),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: Text(
                          status,
                          key: ValueKey(status),
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 13),
              _OrderProgressTrack(progress: progress),
            ],
          );

          final changeButton = PopupMenuButton<String>(
            enabled: canChange,
            tooltip: canChange ? 'Change order status' : _lockedReason,
            onSelected: (value) {
              if (value != status) onStatusChanged(order, value);
            },
            itemBuilder: (context) => [
              for (final value in statuses)
                PopupMenuItem<String>(
                  value: value,
                  height: 58,
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: _statusColor(
                            value,
                            context,
                          ).withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          _statusIcon(value),
                          size: 17,
                          color: _statusColor(value, context),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          value,
                          style: TextStyle(
                            fontWeight: value == status
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      if (value == status)
                        Icon(Icons.check_rounded, color: colors.primary),
                    ],
                  ),
                ),
            ],
            color: colors.surface,
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: BoxDecoration(
                color: canChange
                    ? colors.primary
                    : colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(13),
                boxShadow: canChange
                    ? [
                        BoxShadow(
                          color: colors.primary.withValues(alpha: .18),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    canChange ? Icons.tune_rounded : Icons.lock_outline_rounded,
                    size: 16,
                    color: canChange
                        ? colors.onPrimary
                        : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    canChange ? 'Change status' : 'Status locked',
                    style: TextStyle(
                      color: canChange
                          ? colors.onPrimary
                          : colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  if (canChange) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: colors.onPrimary,
                    ),
                  ],
                ],
              ),
            ),
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summary,
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: canChange
                      ? changeButton
                      : Tooltip(message: _lockedReason, child: changeButton),
                ),
                if (!order.isPaid) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Payment is required before fulfillment can continue.',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: summary),
              const SizedBox(width: 12),
              canChange
                  ? changeButton
                  : Tooltip(message: _lockedReason, child: changeButton),
            ],
          );
        },
      ),
    );
  }

  String get _lockedReason {
    if (!order.isPaid) return 'Payment is required before changing status';
    if (isDelivered) return 'This order has been delivered';
    return 'Status cannot be changed';
  }
}

class _OrderProgressTrack extends StatelessWidget {
  const _OrderProgressTrack({required this.progress});

  final int progress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const steps = ['Processing', 'Shipped', 'Out for Delivery', 'Delivered'];
    return Row(
      children: [
        for (var index = 0; index < steps.length; index++) ...[
          AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: index < progress ? colors.primary : colors.outlineVariant,
              shape: BoxShape.circle,
            ),
          ),
          if (index < steps.length - 1)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: index < progress - 1
                      ? colors.primary.withValues(alpha: .65)
                      : colors.outlineVariant,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

IconData _statusIcon(String status) => switch (_normalizedStatus(status)) {
  'Pending' => Icons.schedule_rounded,
  'Processing' => Icons.inventory_2_outlined,
  'Shipped' => Icons.local_shipping_outlined,
  'Out for Delivery' => Icons.delivery_dining_rounded,
  'Delivered' => Icons.task_alt_rounded,
  'Cancelled' => Icons.cancel_outlined,
  _ => Icons.info_outline_rounded,
};

class _OrderField extends StatelessWidget {
  const _OrderField({
    required this.label,
    required this.value,
    this.width = 150,
    this.maxLines = 2,
  });
  final String label;
  final String value;
  final double width;
  final int maxLines;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            color: Colors.grey[600],
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: .5,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w800,
            fontSize: 11,
            height: 1,
          ),
        ),
      ),
    ),
  );
}

class _OrderStat extends StatelessWidget {
  const _OrderStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 76),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outlineVariant,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _EmptyOrders extends StatelessWidget {
  const _EmptyOrders();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 52, horizontal: 20),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        Icon(
          Icons.receipt_long_outlined,
          size: 42,
          color: Theme.of(context).colorScheme.primary,
        ),
        SizedBox(height: 12),
        Text('No orders yet', style: TextStyle(fontWeight: FontWeight.w800)),
        SizedBox(height: 6),
        Text(
          'New orders will appear here automatically.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey),
        ),
      ],
    ),
  );
}

class _OrdersMessage extends StatelessWidget {
  const _OrdersMessage(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Text(message, textAlign: TextAlign.center),
  );
}

class OrderItemRecord {
  const OrderItemRecord({
    required this.id,
    this.productId,
    required this.model,
    required this.category,
    this.imageUrl,
    required this.quantity,
    this.unitPrice,
    this.lineSubtotal,
  });

  final String id;
  final String? productId;
  final String model;
  final String category;
  final String? imageUrl;
  final int quantity;
  final double? unitPrice;
  final double? lineSubtotal;

  factory OrderItemRecord.fromMap(Map<String, dynamic> row) {
    final nestedProduct = row['product'];
    final product = nestedProduct is Map
        ? Map<String, dynamic>.from(nestedProduct)
        : <String, dynamic>{};
    final quantity = _orderItemNumber(
      row['quantity'] ?? row['qty'] ?? row['count'],
    );
    final unitPrice = _orderItemDouble(
      row['unit_price'] ??
          row['price_each'] ??
          row['item_price'] ??
          row['price'],
    );
    final subtotal = _orderItemDouble(
      row['line_subtotal'] ??
          row['subtotal'] ??
          row['line_total'] ??
          row['total_price'],
    );
    final category =
        (row['category'] ?? row['product_category'] ?? product['category'])
            ?.toString()
            .trim();
    return OrderItemRecord(
      id: (row['id'] ?? _orderProductId(row) ?? 'order-item').toString(),
      productId: _orderProductId(row),
      model: _orderProductName(row).isNotEmpty
          ? _orderProductName(row)
          : _orderProductName(product),
      category: category == null || category.isEmpty
          ? 'Category unavailable'
          : category,
      imageUrl: _orderProductImage(row) ?? _orderProductImage(product),
      quantity: quantity <= 0 ? 1 : quantity,
      unitPrice: unitPrice,
      lineSubtotal: subtotal,
    );
  }

  double subtotalAt(double resolvedUnitPrice) =>
      lineSubtotal ?? quantity * resolvedUnitPrice;
}

Future<String?> resolveOrderPreviewImage({
  required Future<List<Map<String, dynamic>>> itemsFuture,
  required Future<Map<String, dynamic>?> Function(String) productLoader,
  String? fallbackImage,
}) async {
  final items = await itemsFuture;
  for (final row in items) {
    final item = OrderItemRecord.fromMap(row);
    if (item.imageUrl != null) return item.imageUrl;
    if (item.productId == null) continue;
    try {
      final product = await productLoader(item.productId!);
      final image = product?['image_url']?.toString().trim() ?? '';
      if (image.startsWith('https://') || image.startsWith('http://')) {
        return image;
      }
    } catch (_) {
      // The expanded item list reports product-read errors individually.
    }
  }
  return fallbackImage;
}

int _orderItemNumber(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

double? _orderItemDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

class OrderItemsSection extends StatelessWidget {
  const OrderItemsSection({
    super.key,
    required this.itemsFuture,
    required this.productLoader,
  });

  final Future<List<Map<String, dynamic>>> itemsFuture;
  final Future<Map<String, dynamic>?> Function(String) productLoader;

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<Map<String, dynamic>>>(
    future: itemsFuture,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text(
            'Unable to load order items. Verify read access to orders_item.',
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      final items = snapshot.data!
          .map(OrderItemRecord.fromMap)
          .toList(growable: false);
      if (items.isEmpty) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('No appliance items found for this order.'),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Items (${items.length})',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          for (var index = 0; index < items.length; index++)
            _OrderItemTile(
              key: ValueKey('${items[index].id}-$index'),
              item: items[index],
              productFuture: items[index].productId == null
                  ? null
                  : productLoader(items[index].productId!),
            ),
        ],
      );
    },
  );
}

class _OrderItemTile extends StatelessWidget {
  const _OrderItemTile({
    super.key,
    required this.item,
    required this.productFuture,
  });

  final OrderItemRecord item;
  final Future<Map<String, dynamic>?>? productFuture;

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: productFuture,
    builder: (context, snapshot) {
      final product = snapshot.data;
      final model = item.model.isNotEmpty
          ? item.model
          : product?['model']?.toString().trim().isNotEmpty == true
          ? product!['model'].toString().trim()
          : 'Product details unavailable';
      final category = item.category != 'Category unavailable'
          ? item.category
          : product?['category']?.toString().trim().isNotEmpty == true
          ? product!['category'].toString().trim()
          : item.category;
      final imageUrl =
          item.imageUrl ?? product?['image_url']?.toString().trim() ?? '';
      final unitPrice =
          item.unitPrice ?? _orderItemDouble(product?['price']) ?? 0;
      final colors = Theme.of(context).colorScheme;
      return Container(
        key: ValueKey('order-item-${item.id}'),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: ProductImage(
                image: imageUrl,
                width: 58,
                height: 58,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    model,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text('Category: $category'),
                  Text('Quantity: ${item.quantity}'),
                  Text('Unit price: ₱${unitPrice.toStringAsFixed(2)}'),
                  Text(
                    'Line subtotal: ₱${item.subtotalAt(unitPrice).toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (snapshot.hasError)
                    const Text(
                      'Product details unavailable. Check products read access.',
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class OrderRecord {
  const OrderRecord({
    required this.id,
    required this.orderId,
    this.userId,
    this.productId,
    this.shippingAddressId,
    required this.category,
    required this.model,
    this.imageUrl,
    required this.customerName,
    required this.price,
    required this.deliveryFee,
    required this.paymentStatus,
    required this.shippingAddress,
    required this.status,
    this.createdAt,
  });
  final String id;
  final String orderId;
  final String? userId;
  final String? productId;
  final String? shippingAddressId;
  final String category;
  final String model;
  final String? imageUrl;
  final String customerName;
  final double price;
  final double deliveryFee;
  final String paymentStatus;
  final String shippingAddress;
  final String status;
  final DateTime? createdAt;
  bool get isPaid => const [
    'paid',
    'completed',
    'successful',
    'success',
    'succeeded',
  ].contains(paymentStatus.trim().toLowerCase());
  bool get isCancelled => _normalizedStatus(status) == 'Cancelled';

  factory OrderRecord.fromMap(Map<String, dynamic> row) {
    final status = _normalizedStatus(row['status'] as String? ?? 'Pending');
    return OrderRecord(
      id: row['id'].toString(),
      orderId: (row['order_id'] ?? row['id']).toString(),
      userId: row['user_id']?.toString(),
      productId: _orderProductId(row),
      shippingAddressId: row['shipping_address_id']?.toString(),
      category: 'Unknown',
      model: _orderProductName(row),
      imageUrl: _orderProductImage(row),
      customerName: (row['customer_name'] ?? 'Customer').toString(),
      price: (row['total_amount'] as num?)?.toDouble() ?? 0,
      deliveryFee:
          _orderItemDouble(row['delivery_fee'] ?? row['shipping_fee']) ?? 0,
      paymentStatus: _titleCase(
        (row['payment_status'] ?? 'Pending').toString(),
      ),
      shippingAddress: _shippingAddress(row),
      status: status,
      createdAt: DateTime.tryParse(
        (row['created_at'] ?? '').toString(),
      )?.toLocal(),
    );
  }
}

String _shippingAddress(Map<String, dynamic> row) {
  final address =
      row['full_address'] ??
      row['formatted_address'] ??
      row['shipping_address'] ??
      row['delivery_address'] ??
      row['customer_address'] ??
      row['address'] ??
      row['shippingAddress'] ??
      row['deliveryAddress'];
  if (address is Map) {
    final parts =
        [
              address['house_number'],
              address['line1'] ??
                  address['address_line_1'] ??
                  address['street'] ??
                  address['street_address'],
              address['line2'] ?? address['address_line_2'],
              address['barangay'],
              address['city'] ?? address['municipality'],
              address['state'] ?? address['province'],
              address['postal_code'] ?? address['zip'] ?? address['zip_code'],
              address['country'],
            ]
            .map((part) => part?.toString().trim() ?? '')
            .where((part) => part.isNotEmpty);
    final result = parts.join(', ');
    if (result.isNotEmpty) return result;
  } else if (address != null && address.toString().trim().isNotEmpty) {
    return address.toString().trim();
  }
  final parts =
      [
            row['house_number'],
            row['address_line_1'] ?? row['street_address'] ?? row['street'],
            row['address_line_2'],
            row['barangay'],
            row['city'] ?? row['municipality'],
            row['province'] ?? row['state'],
            row['postal_code'] ?? row['zip_code'] ?? row['zip'],
            row['country'],
          ]
          .map((part) => part?.toString().trim() ?? '')
          .where((part) => part.isNotEmpty);
  final result = parts.join(', ');
  if (result.isNotEmpty) return result;
  return 'Not provided';
}

String? _orderProductId(Map<String, dynamic> row) {
  final nestedProduct = row['product'];
  final nestedItem = row['item'];
  final value =
      row['product_id'] ??
      row['item_id'] ??
      row['appliance_id'] ??
      row['catalog_product_id'] ??
      row['product_uuid'] ??
      row['productId'] ??
      row['applianceId'] ??
      (nestedProduct is Map ? nestedProduct['id'] : null) ??
      (nestedItem is Map ? nestedItem['id'] : null);
  final result = value?.toString().trim();
  return result == null || result.isEmpty ? null : result;
}

String? _orderProductImage(Map<String, dynamic> row) {
  final nestedProduct = row['product'];
  final nestedItem = row['item'];
  final values = [
    row['image_url'],
    row['image'],
    row['product_image_url'],
    row['product_image'],
    nestedProduct is Map
        ? nestedProduct['image_url'] ?? nestedProduct['image']
        : null,
    nestedItem is Map ? nestedItem['image_url'] ?? nestedItem['image'] : null,
  ];
  for (final value in values) {
    final image = value?.toString().trim() ?? '';
    if (image.startsWith('https://') || image.startsWith('http://')) {
      return image;
    }
  }
  return null;
}

String _orderProductName(Map<String, dynamic> row) {
  final nestedProduct = row['product'];
  final nestedItem = row['item'];
  final values = [
    row['model'],
    row['product_model'],
    row['model_name'],
    row['product_name'],
    row['item_name'],
    row['appliance_model'],
    row['name'],
    row['title'],
    nestedProduct is Map ? nestedProduct['model'] : nestedProduct,
    nestedProduct is Map ? nestedProduct['name'] : null,
    nestedProduct is Map ? nestedProduct['title'] : null,
    nestedItem is Map ? nestedItem['model'] : nestedItem,
    nestedItem is Map ? nestedItem['name'] : null,
    nestedItem is Map ? nestedItem['title'] : null,
    row['appliance'] is Map ? row['appliance']['model'] : row['appliance'],
  ];
  for (final value in values) {
    final name = value?.toString().trim() ?? '';
    if (name.isNotEmpty && name.toLowerCase() != 'null') return name;
  }
  return '';
}

class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.orderId,
    required this.paymentMethod,
    required this.amount,
    required this.status,
    this.customerName = '',
    this.model = '',
    this.imageUrl,
    this.createdAt,
  });
  final String id;
  final String orderId;
  final String paymentMethod;
  final double amount;
  final String status;
  final String customerName;
  final String model;
  final String? imageUrl;
  final DateTime? createdAt;

  bool get isSuccessful => const [
    'paid',
    'completed',
    'successful',
  ].contains(status.trim().toLowerCase());

  bool get isFailed => const [
    'failed',
    'expired',
    'cancelled',
    'refunded',
  ].contains(status.trim().toLowerCase());

  factory PaymentRecord.fromMap(Map<String, dynamic> row) => PaymentRecord(
    id: row['id'].toString(),
    orderId: row['order_id'].toString(),
    paymentMethod: (row['payment_method'] ?? 'Unknown').toString(),
    amount: (row['amount'] as num?)?.toDouble() ?? 0,
    status: _titleCase((row['status'] ?? 'Pending').toString()),
    customerName: (row['customer_name'] ?? row['email'] ?? '').toString(),
    model: _orderProductName(row),
    imageUrl: _orderProductImage(row),
    createdAt: DateTime.tryParse(
      (row['created_at'] ?? '').toString(),
    )?.toLocal(),
  );
}

String _normalizedStatus(String value) {
  final normalized = value.trim().toLowerCase();
  return _OrdersPageState.statuses.firstWhere(
    (status) => status.toLowerCase() == normalized,
    orElse: () => 'Pending',
  );
}

List<String> _availableStatuses(String current) {
  final normalizedCurrent = _normalizedStatus(current);
  if (normalizedCurrent == 'Cancelled') return [normalizedCurrent];
  final index = _OrdersPageState.statuses.indexOf(normalizedCurrent);
  return _OrdersPageState.statuses
      .sublist(index < 0 ? 0 : index)
      .where((status) => status != 'Cancelled')
      .toList();
}

String _titleCase(String value) => value.isEmpty
    ? value
    : value[0].toUpperCase() + value.substring(1).toLowerCase();

String _orderFilterLabel(_OrderFilter filter) => switch (filter) {
  _OrderFilter.all => 'All statuses',
  _OrderFilter.awaitingPayment => 'Awaiting payment',
  _OrderFilter.paid => 'Paid',
  _OrderFilter.delivered => 'Delivered',
  _OrderFilter.cancelled => 'Cancelled',
};

String _orderDateLabel(DateTime? date) {
  if (date == null) return '—';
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
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}

Color _paymentColor(String status) {
  switch (status.trim().toLowerCase()) {
    case 'paid':
    case 'completed':
    case 'successful':
    case 'success':
    case 'succeeded':
      return const Color(0xFF247A58);
    case 'failed':
    case 'cancelled':
    case 'canceled':
      return const Color(0xFFB3261E);
    default:
      return const Color(0xFFB06B16);
  }
}

Color _statusColor(String status, BuildContext context) {
  switch (_normalizedStatus(status)) {
    case 'Pending':
    case 'Processing':
      return amber;
    case 'Shipped':
      return Theme.of(context).colorScheme.primary;
    case 'Out for Delivery':
      return const Color(0xFF8A55A5);
    case 'Delivered':
      return const Color(0xFF247A58);
    case 'Cancelled':
      return const Color(0xFFB3261E);
    default:
      return amber;
  }
}

class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key, this.authClient});
  final SupabaseClient? authClient;

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  static const _pageSize = 6;
  String searchQuery = '';
  String activityFilter = 'All customers';
  String sortBy = 'Highest spending';
  int page = 0;
  late final Future<List<Map<String, dynamic>>> _ordersFuture;

  @override
  void initState() {
    super.initState();
    _ordersFuture = widget.authClient == null
        ? Future.value(const <Map<String, dynamic>>[])
        : widget.authClient!
              .from('orders')
              .select()
              .order('created_at', ascending: false);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.authClient == null) {
      return const PageFrame(
        title: 'Customers',
        subtitle: 'Understand your customers and their purchase activity.',
        child: _CustomersMessage('Connect your database to view customers.'),
      );
    }
    return PageFrame(
      title: 'Customers',
      subtitle: 'Understand your customers and their purchase activity.',
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _ordersFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _CustomersMessage(
              'Unable to load customers from the orders table.',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final allCustomers = _CustomerSummary.fromRows(snapshot.data!);
          final totalSpent = allCustomers.fold<double>(
            0,
            (total, customer) => total + customer.totalSpent,
          );
          final paidOrders = allCustomers.fold<int>(
            0,
            (total, customer) => total + customer.orderCount,
          );
          final repeatCustomers = allCustomers
              .where((customer) => customer.orderCount > 1)
              .length;
          final query = searchQuery.trim().toLowerCase();
          final customers = allCustomers.where((customer) {
            final matchesSearch =
                query.isEmpty ||
                customer.name.toLowerCase().contains(query) ||
                customer.email.toLowerCase().contains(query);
            final matchesActivity = switch (activityFilter) {
              'Repeat customers' => customer.orderCount > 1,
              'One-time customers' => customer.orderCount == 1,
              _ => true,
            };
            return matchesSearch && matchesActivity;
          }).toList();
          switch (sortBy) {
            case 'Most orders':
              customers.sort((a, b) => b.orderCount.compareTo(a.orderCount));
              break;
            case 'Recently active':
              customers.sort(
                (a, b) => (b.lastPurchase ?? DateTime(0)).compareTo(
                  a.lastPurchase ?? DateTime(0),
                ),
              );
              break;
            default:
              customers.sort((a, b) => b.totalSpent.compareTo(a.totalSpent));
              break;
          }
          final pageCount = (customers.length / _pageSize).ceil();
          final currentPage = pageCount == 0 ? 0 : page.clamp(0, pageCount - 1);
          final start = currentPage * _pageSize;
          final pageCustomers = customers.skip(start).take(_pageSize).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900
                      ? 4
                      : constraints.maxWidth >= 540
                      ? 2
                      : 1;
                  const spacing = 12.0;
                  final width =
                      (constraints.maxWidth - spacing * (columns - 1)) /
                      columns;
                  final stats = [
                    _CustomerStat(
                      label: 'Total customers',
                      value: '${allCustomers.length}',
                      icon: Icons.people_alt_outlined,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    _CustomerStat(
                      label: 'Delivered revenue',
                      value: '₱${totalSpent.toStringAsFixed(2)}',
                      icon: Icons.payments_outlined,
                      color: const Color(0xFF4266A7),
                    ),
                    _CustomerStat(
                      label: 'Paid orders',
                      value: '$paidOrders',
                      icon: Icons.receipt_long_outlined,
                      color: const Color(0xFF0E796D),
                    ),
                    _CustomerStat(
                      label: 'Repeat customers',
                      value: '$repeatCustomers',
                      icon: Icons.repeat_rounded,
                      color: const Color(0xFF8358EF),
                    ),
                  ];
                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      for (final stat in stats)
                        SizedBox(width: width, child: stat),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              _customerToolbar(context),
              const SizedBox(height: 14),
              _customerRegister(
                context,
                pageCustomers,
                customerCount: customers.length,
                start: start,
                end: start + pageCustomers.length,
                page: currentPage,
                pageCount: pageCount,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _customerToolbar(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final search = TextField(
        onChanged: (value) => setState(() {
          searchQuery = value;
          page = 0;
        }),
        decoration: InputDecoration(
          hintText: 'Search customer name or email',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: searchQuery.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () => setState(() {
                    searchQuery = '';
                    page = 0;
                  }),
                  icon: const Icon(Icons.close),
                ),
        ),
      );
      final activity = _customerDropdown(
        label: 'Purchase activity',
        value: activityFilter,
        values: const [
          'All customers',
          'Repeat customers',
          'One-time customers',
        ],
        onChanged: (value) => setState(() {
          activityFilter = value;
          page = 0;
        }),
      );
      final sorting = _customerDropdown(
        label: 'Sort by',
        value: sortBy,
        values: const ['Highest spending', 'Most orders', 'Recently active'],
        onChanged: (value) => setState(() {
          sortBy = value;
          page = 0;
        }),
      );
      if (constraints.maxWidth >= 900) {
        return Row(
          children: [
            Expanded(flex: 5, child: search),
            const SizedBox(width: 12),
            SizedBox(width: 205, child: activity),
            const SizedBox(width: 12),
            SizedBox(width: 195, child: sorting),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          search,
          const SizedBox(height: 10),
          if (constraints.maxWidth < 470) ...[
            activity,
            const SizedBox(height: 10),
            sorting,
          ] else
            Row(
              children: [
                Expanded(child: activity),
                const SizedBox(width: 10),
                Expanded(child: sorting),
              ],
            ),
        ],
      );
    },
  );

  Widget _customerDropdown({
    required String label,
    required String value,
    required List<String> values,
    required ValueChanged<String> onChanged,
  }) => _CommerceFilterDropdown<String>(
    value: value,
    label: label,
    leadingIcon: label == 'Sort by'
        ? Icons.swap_vert_rounded
        : Icons.groups_2_outlined,
    options: [
      for (final option in values)
        _CommerceDropdownOption(option, option, switch (option) {
          'All customers' => Icons.groups_2_outlined,
          'Repeat customers' => Icons.repeat_rounded,
          'One-time customers' => Icons.person_outline_rounded,
          'Highest spending' => Icons.trending_up_rounded,
          'Most orders' => Icons.shopping_bag_outlined,
          'Recently active' => Icons.schedule_rounded,
          _ => Icons.circle_outlined,
        }),
    ],
    onChanged: (next) {
      if (next != null) onChanged(next);
    },
  );

  Widget _customerRegister(
    BuildContext context,
    List<_CustomerSummary> customers, {
    required int customerCount,
    required int start,
    required int end,
    required int page,
    required int pageCount,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          if (customers.isEmpty)
            const _CustomersMessage('No customers match your filters.')
          else ...[
            if (MediaQuery.sizeOf(context).width >= 850)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: _customerHeading(context, 'CUSTOMER'),
                    ),
                    Expanded(child: _customerHeading(context, 'PAID ORDERS')),
                    Expanded(
                      flex: 2,
                      child: _customerHeading(context, 'TOTAL SPENT'),
                    ),
                    Expanded(
                      flex: 2,
                      child: _customerHeading(context, 'LAST PURCHASE'),
                    ),
                    SizedBox(
                      width: 130,
                      child: _customerHeading(context, 'ACTION'),
                    ),
                  ],
                ),
              ),
            const Divider(height: 1),
            for (var index = 0; index < customers.length; index++) ...[
              _customerRow(context, customers[index], start + index + 1),
              if (index < customers.length - 1)
                Divider(
                  height: 1,
                  color: colors.outlineVariant.withValues(alpha: .6),
                ),
            ],
          ],
          if (customerCount > 0) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Showing ${start + 1} to $end of $customerCount customers',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Previous page',
                    visualDensity: VisualDensity.compact,
                    onPressed: page > 0
                        ? () => setState(() => this.page = page - 1)
                        : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  if (pageCount > 0)
                    Text(
                      '${page + 1} / $pageCount',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Next page',
                    visualDensity: VisualDensity.compact,
                    onPressed: page + 1 < pageCount
                        ? () => setState(() => this.page = page + 1)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _customerHeading(BuildContext context, String label) => Text(
    label,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontSize: 9,
      fontWeight: FontWeight.w800,
      letterSpacing: .4,
    ),
  );

  Widget _customerRow(
    BuildContext context,
    _CustomerSummary customer,
    int rank,
  ) {
    final colors = Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 850;
    final initials = customer.name
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    final avatarColor = _customerAvatarColor(customer.name);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      child: Row(
        children: [
          Expanded(
            flex: compact ? 5 : 4,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: avatarColor.withValues(alpha: .14),
                  child: Text(
                    initials.isEmpty ? '?' : initials,
                    style: TextStyle(
                      color: avatarColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        customer.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onSurface,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (customer.email.isNotEmpty)
                        Text(
                          customer.email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!compact) ...[
            Expanded(
              child: Text(
                '${customer.orderCount}',
                style: const TextStyle(fontSize: 11),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                '₱${customer.totalSpent.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _orderDateLabel(customer.lastPurchase),
                    style: const TextStyle(fontSize: 10),
                  ),
                  if (customer.lastProduct.isNotEmpty)
                    Text(
                      customer.lastProduct,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 9,
                      ),
                    ),
                ],
              ),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${customer.orderCount} paid',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 9,
                    ),
                  ),
                  Text(
                    '₱${customer.totalSpent.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          SizedBox(
            width: compact ? 40 : 130,
            child: compact
                ? IconButton(
                    tooltip: 'View customer details',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _showCustomerDetails(context, customer),
                    icon: const Icon(Icons.more_vert, size: 19),
                  )
                : TextButton(
                    onPressed: () => _showCustomerDetails(context, customer),
                    child: const Text('View details'),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _showCustomerDetails(
    BuildContext context,
    _CustomerSummary customer,
  ) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(customer.name),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (customer.email.isNotEmpty) ...[
              Text(customer.email),
              const SizedBox(height: 16),
            ],
            _OrderField(
              label: 'Successful orders',
              value: '${customer.orderCount}',
            ),
            const SizedBox(height: 12),
            _OrderField(
              label: 'Total spent',
              value: '₱${customer.totalSpent.toStringAsFixed(2)}',
            ),
            const SizedBox(height: 12),
            _OrderField(
              label: 'Last purchase',
              value: _orderDateLabel(customer.lastPurchase),
            ),
            if (customer.lastProduct.isNotEmpty) ...[
              const SizedBox(height: 12),
              _OrderField(label: 'Latest product', value: customer.lastProduct),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

class _CustomersMessage extends StatelessWidget {
  const _CustomersMessage(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Text(message, textAlign: TextAlign.center),
  );
}

class _CustomerSummary {
  _CustomerSummary(this.name);
  final String name;
  String email = '';
  String lastProduct = '';
  DateTime? lastPurchase;
  double totalSpent = 0;
  int orderCount = 0;

  static List<_CustomerSummary> fromRows(List<Map<String, dynamic>> rows) {
    final summaries = <String, _CustomerSummary>{};
    for (final row in rows) {
      final paymentStatus = (row['payment_status'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      final orderStatus = (row['status'] ?? '').toString().trim().toLowerCase();
      final successfullyPurchased = [
        'paid',
        'completed',
        'successful',
      ].contains(paymentStatus);
      final successfullyFulfilled = [
        'received',
        'delivered',
      ].contains(orderStatus);
      if (!successfullyPurchased && !successfullyFulfilled) {
        continue;
      }
      final name = (row['customer_name'] ?? '').toString().trim();
      if (name.isEmpty) continue;
      final key = name.toLowerCase();
      final customer = summaries.putIfAbsent(key, () => _CustomerSummary(name));
      customer.orderCount++;
      if (orderStatus == 'delivered') {
        customer.totalSpent += (row['total_amount'] as num?)?.toDouble() ?? 0;
      }
      final email =
          (row['customer_email'] ?? row['email'] ?? row['user_email'] ?? '')
              .toString()
              .trim();
      if (customer.email.isEmpty && email.isNotEmpty) customer.email = email;
      final purchaseDate = DateTime.tryParse(
        (row['created_at'] ?? '').toString(),
      )?.toLocal();
      if (purchaseDate != null &&
          (customer.lastPurchase == null ||
              purchaseDate.isAfter(customer.lastPurchase!))) {
        customer.lastPurchase = purchaseDate;
        customer.lastProduct = _orderProductName(row);
      }
    }
    return summaries.values.toList()
      ..sort((a, b) => b.totalSpent.compareTo(a.totalSpent));
  }
}

class _CustomerStat extends StatelessWidget {
  const _CustomerStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.onTap,
    this.isSelected = false,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final card = Container(
      constraints: const BoxConstraints(minHeight: 82),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(
        color: isSelected ? color.withValues(alpha: .06) : colors.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: isSelected
              ? color.withValues(alpha: .55)
              : colors.outlineVariant,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .11),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 10,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: card,
      ),
    );
  }
}

Color _customerAvatarColor(String name) {
  const palette = [
    Color(0xFF2878EF),
    Color(0xFF8358EF),
    Color(0xFF159B77),
    Color(0xFFE28A2B),
    Color(0xFFD64F67),
  ];
  return palette[(name.hashCode & 0x7fffffff) % palette.length];
}

enum _PaymentPeriod { day, week, month, year }

enum _PaymentSummaryFilter {
  all,
  collectedRevenue,
  deliveredOrders,
  successfulPayments,
  awaitingPayments,
  failedPayments,
}

bool _isWithinPaymentPeriod(
  DateTime? date,
  _PaymentPeriod period,
  DateTime selectedDate,
) {
  if (date == null) return false;
  final start = switch (period) {
    _PaymentPeriod.day => DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    ),
    _PaymentPeriod.week => DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    ).subtract(Duration(days: selectedDate.weekday - 1)),
    _PaymentPeriod.month => DateTime(selectedDate.year, selectedDate.month),
    _PaymentPeriod.year => DateTime(selectedDate.year),
  };
  final end = switch (period) {
    _PaymentPeriod.day => start.add(const Duration(days: 1)),
    _PaymentPeriod.week => start.add(const Duration(days: 7)),
    _PaymentPeriod.month => DateTime(start.year, start.month + 1),
    _PaymentPeriod.year => DateTime(start.year + 1),
  };
  return !date.isBefore(start) && date.isBefore(end);
}

class _DeliveredRevenueStat extends StatelessWidget {
  const _DeliveredRevenueStat({
    required this.client,
    required this.period,
    required this.selectedDate,
    required this.isSelected,
    required this.onTap,
  });

  final SupabaseClient client;
  final _PaymentPeriod period;
  final DateTime selectedDate;
  final bool isSelected;
  final ValueChanged<Set<String>> onTap;

  @override
  Widget build(BuildContext context) {
    final color = const Color(0xFF0E796D);
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: client
          .from('orders')
          .stream(primaryKey: ['id'])
          .order('created_at', ascending: false),
      builder: (context, snapshot) {
        final orders = snapshot.data ?? const <Map<String, dynamic>>[];
        final stat = _CustomerStat(
          label: 'Delivered orders value',
          value: snapshot.hasError
              ? 'Unavailable'
              : snapshot.hasData
              ? '₱${_deliveredTotal(orders).toStringAsFixed(2)}'
              : '—',
          icon: Icons.local_shipping_outlined,
          color: color,
          isSelected: isSelected,
          onTap: snapshot.hasData
              ? () => onTap(_deliveredOrderReferences(orders))
              : null,
        );
        if (snapshot.hasError) {
          return Tooltip(
            message: 'Unable to load delivered orders: ${snapshot.error}',
            child: stat,
          );
        }
        return stat;
      },
    );
  }

  double _deliveredTotal(List<Map<String, dynamic>> orders) {
    return orders.fold<double>(0, (total, order) {
      if (order['status']?.toString().trim().toLowerCase() != 'delivered') {
        return total;
      }
      final date = DateTime.tryParse(
        (order['created_at'] ?? '').toString(),
      )?.toLocal();
      if (!_isWithinPaymentPeriod(date, period, selectedDate)) return total;

      final rawAmount =
          order['total_amount'] ??
          order['total_price'] ??
          order['amount'] ??
          order['price'];
      final amount = rawAmount is num
          ? rawAmount.toDouble()
          : double.tryParse(rawAmount?.toString() ?? '') ?? 0;
      return total + amount;
    });
  }

  Set<String> _deliveredOrderReferences(List<Map<String, dynamic>> orders) => {
    for (final order in orders)
      if (order['status']?.toString().trim().toLowerCase() == 'delivered' &&
          _isWithinPaymentPeriod(
            DateTime.tryParse(
              (order['created_at'] ?? '').toString(),
            )?.toLocal(),
            period,
            selectedDate,
          )) ...[
        if (order['id'] != null) order['id'].toString().toLowerCase(),
        if (order['order_id'] != null)
          order['order_id'].toString().toLowerCase(),
      ],
  };
}

class PaymentsPage extends StatefulWidget {
  const PaymentsPage({super.key, this.authClient});
  final SupabaseClient? authClient;
  @override
  State<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<PaymentsPage> {
  static const _pageSize = 6;
  _PaymentSummaryFilter selectedSummaryFilter = _PaymentSummaryFilter.all;
  Set<String> _deliveredOrderReferences = {};
  _PaymentPeriod period = _PaymentPeriod.month;
  DateTime selectedDate = DateTime.now();
  String searchQuery = '';
  String selectedPaymentStatus = 'All statuses';
  int page = 0;
  Future<List<_CategorySale>>? _categorySalesFuture;
  final Map<String, Future<_PaymentOrderInfo>> _orderInfoCache = {};

  Future<List<_CategorySale>> get _categorySales =>
      _categorySalesFuture ??= _loadCategorySales();

  Future<String> _loadPaymentModel(PaymentRecord payment) async {
    final client = widget.authClient!;
    try {
      final orderId = payment.orderId;
      if (orderId.isEmpty || orderId == 'null') return 'Model unavailable';
      final order =
          await client
              .from('orders')
              .select()
              .eq('id', orderId)
              .maybeSingle() ??
          await client
              .from('orders')
              .select()
              .eq('order_id', orderId)
              .maybeSingle();
      if (order == null) return 'Model unavailable';
      final model = _orderProductName(order);
      if (model.isNotEmpty) return model;
      final productId = _orderProductId(order);
      if (productId == null) return 'Model unavailable';
      final product = await client
          .from('products')
          .select('model')
          .eq('id', productId)
          .maybeSingle();
      final productModel = product?['model']?.toString().trim() ?? '';
      return productModel.isEmpty ? 'Model unavailable' : productModel;
    } catch (_) {
      return 'Model unavailable';
    }
  }

  Future<_PaymentOrderInfo> _loadPaymentOrderInfo(PaymentRecord payment) {
    return _orderInfoCache.putIfAbsent(payment.orderId, () async {
      final client = widget.authClient!;
      final order =
          await client
              .from('orders')
              .select()
              .eq('id', payment.orderId)
              .maybeSingle() ??
          await client
              .from('orders')
              .select()
              .eq('order_id', payment.orderId)
              .maybeSingle();
      if (order == null) {
        return _PaymentOrderInfo(
          customerName: payment.customerName.isEmpty
              ? 'Customer unavailable'
              : payment.customerName,
          model: payment.model.isEmpty ? 'Product unavailable' : payment.model,
          imageUrl: payment.imageUrl,
        );
      }
      var model = payment.model.isNotEmpty
          ? payment.model
          : _orderProductName(order);
      var image = payment.imageUrl ?? _orderProductImage(order);
      final productId = _orderProductId(order);
      if (productId != null && (model.isEmpty || image == null)) {
        final product = await client
            .from('products')
            .select('model, image_url')
            .eq('id', productId)
            .maybeSingle();
        if (model.isEmpty && product != null) {
          model = product['model']?.toString().trim() ?? '';
        }
        if (image == null && product != null) {
          image = product['image_url']?.toString().trim();
        }
      }
      return _PaymentOrderInfo(
        customerName:
            (order['customer_name'] ??
                    (payment.customerName.isEmpty
                        ? 'Customer'
                        : payment.customerName))
                .toString(),
        model: model.isEmpty ? 'Product unavailable' : model,
        imageUrl: image,
      );
    });
  }

  Future<List<_CategorySale>> _loadCategorySales() async {
    final client = widget.authClient!;
    final orders = await client.from('orders').select();
    final products = await client.from('products').select('id, category');
    final productCategories = {
      for (final product in products)
        if (product['id'] != null && product['category'] != null)
          product['id'].toString(): product['category'].toString(),
    };
    final counts = <String, int>{};
    for (final row in orders) {
      final order = OrderRecord.fromMap(row);
      final paymentStatus = (row['payment_status'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      if (!_inSelectedOrderPeriod(order) ||
          !const ['paid', 'completed', 'successful'].contains(paymentStatus)) {
        continue;
      }
      final nestedProduct = row['product'] ?? row['item'];
      final savedCategory =
          row['category'] ??
          row['category_name'] ??
          row['product_category'] ??
          (nestedProduct is Map ? nestedProduct['category'] : null);
      final productId = _orderProductId(row);
      final category = savedCategory?.toString().trim().isNotEmpty == true
          ? savedCategory.toString().trim()
          : productCategories[productId] ?? 'Uncategorized';
      final quantityValue = row['quantity'] ?? row['qty'] ?? 1;
      final quantity = quantityValue is num
          ? quantityValue.toInt()
          : int.tryParse(quantityValue.toString()) ?? 1;
      if (quantity <= 0) continue;
      counts[category] = (counts[category] ?? 0) + quantity;
    }
    return counts.entries
        .map((entry) => _CategorySale(entry.key, entry.value))
        .toList()
      ..sort((a, b) => b.quantity.compareTo(a.quantity));
  }

  bool _inSelectedOrderPeriod(OrderRecord order) {
    final date = order.createdAt;
    if (date == null) return false;
    final start = _periodStart;
    final end = switch (period) {
      _PaymentPeriod.day => start.add(const Duration(days: 1)),
      _PaymentPeriod.week => start.add(const Duration(days: 7)),
      _PaymentPeriod.month => DateTime(start.year, start.month + 1),
      _PaymentPeriod.year => DateTime(start.year + 1),
    };
    return !date.isBefore(start) && date.isBefore(end);
  }

  void _showReceipt(PaymentRecord payment) {
    final modelFuture = _loadPaymentModel(payment);
    showDialog<void>(
      context: context,
      builder: (context) =>
          _PaymentReceiptDialog(payment: payment, modelFuture: modelFuture),
    );
  }

  void _showCategorySales() {
    final salesFuture = _categorySales;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sales by category'),
        content: FutureBuilder<List<_CategorySale>>(
          future: salesFuture,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Text('Unable to load category sales.');
            }
            if (!snapshot.hasData) {
              return const SizedBox(
                height: 100,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.data!.isEmpty) {
              return const Text('No paid sales in this period.');
            }
            return SizedBox(
              width: 340,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: snapshot.data!.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final sale = snapshot.data![index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(sale.category),
                      trailing: Text(
                        '${sale.quantity} sold',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.authClient == null) {
      return const PageFrame(
        title: 'Payments',
        subtitle: 'Review payment status by order.',
        child: _EmptyPayments(),
      );
    }
    return PageFrame(
      title: 'Payments',
      subtitle: 'Review payment activity by day, week, month, or year.',
      child: StreamBuilder<List<Map<String, dynamic>>>(
        stream: widget.authClient!
            .from('payments') // Changed from 'orders' to 'payments'
            .stream(primaryKey: ['id'])
            .order('created_at', ascending: false),
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return const _PaymentMessage('Unable to load payment records.');
          if (!snapshot.hasData)
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(),
              ),
            );
          final allPayments = snapshot.data!
              .map(PaymentRecord.fromMap)
              .toList();
          final periodPayments = allPayments.where(_inSelectedPeriod).toList();
          final query = searchQuery.trim().toLowerCase();
          final categoryPayments =
              selectedSummaryFilter == _PaymentSummaryFilter.deliveredOrders
              ? allPayments
              : periodPayments;
          final payments = categoryPayments.where((payment) {
            if (!_matchesSummaryFilter(payment)) return false;
            final matchesQuery =
                query.isEmpty ||
                payment.orderId.toLowerCase().contains(query) ||
                payment.customerName.toLowerCase().contains(query) ||
                payment.paymentMethod.toLowerCase().contains(query) ||
                payment.status.toLowerCase().contains(query);
            final matchesStatus = switch (selectedPaymentStatus) {
              'Paid' => payment.isSuccessful,
              'Awaiting' => !payment.isSuccessful && !payment.isFailed,
              'Failed / expired' => payment.isFailed,
              _ => true,
            };
            return matchesQuery && matchesStatus;
          }).toList();
          payments.sort(
            (a, b) => (b.createdAt ?? DateTime(0)).compareTo(
              a.createdAt ?? DateTime(0),
            ),
          );
          final collected = periodPayments
              .where((payment) => payment.isSuccessful)
              .fold<double>(0, (sum, payment) => sum + payment.amount);
          final successful = periodPayments
              .where((payment) => payment.isSuccessful)
              .length;
          final awaiting = periodPayments
              .where((payment) => !payment.isSuccessful && !payment.isFailed)
              .length;
          final failed = periodPayments
              .where((payment) => payment.isFailed)
              .length;
          final pageCount = (payments.length / _pageSize).ceil();
          final currentPage = pageCount == 0 ? 0 : page.clamp(0, pageCount - 1);
          final start = currentPage * _pageSize;
          final visiblePayments = payments.skip(start).take(_pageSize).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _paymentToolbar(context),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900
                      ? 5
                      : constraints.maxWidth >= 460
                      ? 2
                      : 1;
                  const spacing = 12.0;
                  final width =
                      (constraints.maxWidth - spacing * (columns - 1)) /
                      columns;
                  final stats = [
                    _CustomerStat(
                      label: 'Collected revenue',
                      value: '₱${collected.toStringAsFixed(2)}',
                      icon: Icons.account_balance_wallet_outlined,
                      color: Theme.of(context).colorScheme.primary,
                      onTap: () => _selectSummaryFilter(
                        _PaymentSummaryFilter.collectedRevenue,
                      ),
                      isSelected:
                          selectedSummaryFilter ==
                          _PaymentSummaryFilter.collectedRevenue,
                    ),
                    _DeliveredRevenueStat(
                      client: widget.authClient!,
                      period: period,
                      selectedDate: selectedDate,
                      isSelected:
                          selectedSummaryFilter ==
                          _PaymentSummaryFilter.deliveredOrders,
                      onTap: (references) => _selectSummaryFilter(
                        _PaymentSummaryFilter.deliveredOrders,
                        deliveredOrderReferences: references,
                      ),
                    ),
                    _CustomerStat(
                      label: 'Successful payments',
                      value: '$successful',
                      icon: Icons.check_circle_outline_rounded,
                      color: const Color(0xFF0E796D),
                      onTap: () => _selectSummaryFilter(
                        _PaymentSummaryFilter.successfulPayments,
                      ),
                      isSelected:
                          selectedSummaryFilter ==
                          _PaymentSummaryFilter.successfulPayments,
                    ),
                    _CustomerStat(
                      label: 'Awaiting payment',
                      value: '$awaiting',
                      icon: Icons.schedule_rounded,
                      color: const Color(0xFFB06B16),
                      onTap: () => _selectSummaryFilter(
                        _PaymentSummaryFilter.awaitingPayments,
                      ),
                      isSelected:
                          selectedSummaryFilter ==
                          _PaymentSummaryFilter.awaitingPayments,
                    ),
                    _CustomerStat(
                      label: 'Failed / expired',
                      value: '$failed',
                      icon: Icons.cancel_outlined,
                      color: const Color(0xFFB95037),
                      onTap: () => _selectSummaryFilter(
                        _PaymentSummaryFilter.failedPayments,
                      ),
                      isSelected:
                          selectedSummaryFilter ==
                          _PaymentSummaryFilter.failedPayments,
                    ),
                  ];
                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      for (final stat in stats)
                        SizedBox(width: width, child: stat),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              _PaymentRevenueChart(
                payments: periodPayments,
                period: period,
                selectedDate: selectedDate,
                onPeriodChanged: (value) => setState(() {
                  period = value;
                  page = 0;
                  _categorySalesFuture = null;
                  selectedSummaryFilter = _PaymentSummaryFilter.all;
                  _deliveredOrderReferences = {};
                }),
              ),
              const SizedBox(height: 14),
              _paymentRegister(
                context,
                visiblePayments,
                totalCount: payments.length,
                start: start,
                page: currentPage,
                pageCount: pageCount,
                categoryLabel: _selectedSummaryLabel,
                onPageChanged: (value) => setState(() => page = value),
                onReceiptTap: _showReceipt,
                orderInfoFor: _loadPaymentOrderInfo,
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _showCategorySales,
                  icon: const Icon(Icons.pie_chart_outline, size: 18),
                  label: const Text('View sales by category'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _paymentToolbar(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final search = TextField(
        onChanged: (value) => setState(() {
          searchQuery = value;
          page = 0;
        }),
        decoration: InputDecoration(
          hintText: 'Search order ID, customer, or payment method',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: searchQuery.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () => setState(() {
                    searchQuery = '';
                    page = 0;
                  }),
                  icon: const Icon(Icons.close),
                ),
        ),
      );
      final status = _CommerceFilterDropdown<String>(
        value: selectedPaymentStatus,
        label: 'Payment status',
        leadingIcon: Icons.filter_list_rounded,
        options: const [
          _CommerceDropdownOption(
            'All statuses',
            'All statuses',
            Icons.tune_rounded,
          ),
          _CommerceDropdownOption(
            'Paid',
            'Paid',
            Icons.check_circle_outline_rounded,
          ),
          _CommerceDropdownOption(
            'Awaiting',
            'Awaiting',
            Icons.schedule_rounded,
          ),
          _CommerceDropdownOption(
            'Failed / expired',
            'Failed / expired',
            Icons.error_outline_rounded,
          ),
        ],
        onChanged: (value) {
          if (value != null) {
            setState(() {
              selectedPaymentStatus = value;
              page = 0;
            });
          }
        },
      );
      if (constraints.maxWidth >= 1050) {
        return Row(
          children: [
            Expanded(flex: 5, child: search),
            const SizedBox(width: 12),
            Expanded(flex: 5, child: _paymentDateNavigator(context)),
            const SizedBox(width: 12),
            SizedBox(width: 190, child: status),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          search,
          const SizedBox(height: 10),
          _paymentDateNavigator(context),
          const SizedBox(height: 10),
          status,
        ],
      );
    },
  );

  Widget _paymentDateNavigator(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const periods = [
      (_PaymentPeriod.day, 'Day', Icons.today_outlined),
      (_PaymentPeriod.week, 'Week', Icons.view_week_outlined),
      (_PaymentPeriod.month, 'Month', Icons.calendar_month_outlined),
      (_PaymentPeriod.year, 'Year', Icons.event_note_outlined),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 440;
        final navigation = Row(
          children: [
            _paymentDateNavigationButton(
              context,
              tooltip: 'Previous ${_paymentPeriodLabel.toLowerCase()}',
              icon: Icons.chevron_left_rounded,
              onPressed: () => _movePaymentDate(-1),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Center(
                child: TextButton(
                  onPressed: _pickPaymentDate,
                  style: TextButton.styleFrom(
                    foregroundColor: colors.onSurface,
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(
                    _dateLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            _paymentDateNavigationButton(
              context,
              tooltip: 'Next ${_paymentPeriodLabel.toLowerCase()}',
              icon: Icons.chevron_right_rounded,
              onPressed: () => _movePaymentDate(1),
            ),
          ],
        );
        final periodButtons = Row(
          children: [
            for (var index = 0; index < periods.length; index++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: index == 0 ? 0 : 4),
                  child: _paymentPeriodButton(
                    context,
                    paymentPeriod: periods[index].$1,
                    label: periods[index].$2,
                    icon: periods[index].$3,
                  ),
                ),
              ),
          ],
        );

        return Container(
          constraints: BoxConstraints(minHeight: compact ? 94 : 58),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow.withValues(alpha: .55),
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(14),
          ),
          child: compact
              ? Column(
                  children: [
                    SizedBox(height: 40, child: navigation),
                    const SizedBox(height: 4),
                    SizedBox(height: 40, child: periodButtons),
                  ],
                )
              : Row(
                  children: [
                    Expanded(flex: 5, child: navigation),
                    const SizedBox(width: 8),
                    Expanded(flex: 6, child: periodButtons),
                  ],
                ),
        );
      },
    );
  }

  Widget _paymentDateNavigationButton(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        foregroundColor: colors.primary,
        backgroundColor: colors.primary.withValues(alpha: .08),
        minimumSize: const Size(38, 38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
    );
  }

  Widget _paymentPeriodButton(
    BuildContext context, {
    required _PaymentPeriod paymentPeriod,
    required String label,
    required IconData icon,
  }) {
    final colors = Theme.of(context).colorScheme;
    final isSelected = period == paymentPeriod;
    return Tooltip(
      message: label,
      child: Material(
        color: isSelected
            ? colors.primary.withValues(alpha: .12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () => _setPaymentPeriod(paymentPeriod),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: isSelected
                    ? colors.primary.withValues(alpha: .24)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: isSelected ? colors.primary : colors.onSurface,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isSelected ? colors.primary : colors.onSurface,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _setPaymentPeriod(_PaymentPeriod newPeriod) {
    setState(() {
      period = newPeriod;
      page = 0;
      _categorySalesFuture = null;
      selectedSummaryFilter = _PaymentSummaryFilter.all;
      _deliveredOrderReferences = {};
    });
  }

  void _movePaymentDate(int amount) {
    final nextDate = switch (period) {
      _PaymentPeriod.day => DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day + amount,
      ),
      _PaymentPeriod.week => DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day + (7 * amount),
      ),
      _PaymentPeriod.month => DateTime(
        selectedDate.year,
        selectedDate.month + amount,
        1,
      ),
      _PaymentPeriod.year => DateTime(selectedDate.year + amount),
    };
    _setPaymentDate(nextDate);
  }

  void _setPaymentDate(DateTime date) {
    setState(() {
      selectedDate = date;
      page = 0;
      _categorySalesFuture = null;
      selectedSummaryFilter = _PaymentSummaryFilter.all;
      _deliveredOrderReferences = {};
    });
  }

  Future<void> _pickPaymentDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date != null && mounted) _setPaymentDate(date);
  }

  void _selectSummaryFilter(
    _PaymentSummaryFilter filter, {
    Set<String>? deliveredOrderReferences,
  }) {
    setState(() {
      selectedSummaryFilter = selectedSummaryFilter == filter
          ? _PaymentSummaryFilter.all
          : filter;
      if (filter == _PaymentSummaryFilter.deliveredOrders &&
          deliveredOrderReferences != null) {
        _deliveredOrderReferences = deliveredOrderReferences;
      }
      selectedPaymentStatus = 'All statuses';
      page = 0;
    });
  }

  bool _matchesSummaryFilter(PaymentRecord payment) =>
      switch (selectedSummaryFilter) {
        _PaymentSummaryFilter.all => true,
        _PaymentSummaryFilter.collectedRevenue ||
        _PaymentSummaryFilter.successfulPayments => payment.isSuccessful,
        _PaymentSummaryFilter.deliveredOrders =>
          _deliveredOrderReferences.contains(
            payment.orderId.trim().toLowerCase(),
          ),
        _PaymentSummaryFilter.awaitingPayments =>
          !payment.isSuccessful && !payment.isFailed,
        _PaymentSummaryFilter.failedPayments => payment.isFailed,
      };

  String get _selectedSummaryLabel => switch (selectedSummaryFilter) {
    _PaymentSummaryFilter.all => 'Payment',
    _PaymentSummaryFilter.collectedRevenue => 'Collected revenue',
    _PaymentSummaryFilter.deliveredOrders => 'Delivered orders',
    _PaymentSummaryFilter.successfulPayments => 'Successful payments',
    _PaymentSummaryFilter.awaitingPayments => 'Awaiting payments',
    _PaymentSummaryFilter.failedPayments => 'Failed / expired payments',
  };

  Widget _paymentRegister(
    BuildContext context,
    List<PaymentRecord> payments, {
    required int totalCount,
    required int start,
    required int page,
    required int pageCount,
    required String categoryLabel,
    required ValueChanged<int> onPageChanged,
    required ValueChanged<PaymentRecord> onReceiptTap,
    required Future<_PaymentOrderInfo> Function(PaymentRecord) orderInfoFor,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                Icon(
                  Icons.credit_card_rounded,
                  color: colors.primary,
                  size: 19,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    categoryLabel == 'Payment'
                        ? 'Payment transactions'
                        : '$categoryLabel transactions',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                Text(
                  'Total $totalCount records',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (payments.isEmpty)
            const _EmptyPayments()
          else ...[
            if (MediaQuery.sizeOf(context).width >= 850)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 11, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: _paymentHeading(context, 'ORDER / CUSTOMER'),
                    ),
                    Expanded(flex: 2, child: _paymentHeading(context, 'DATE')),
                    Expanded(
                      flex: 2,
                      child: _paymentHeading(context, 'METHOD'),
                    ),
                    Expanded(
                      flex: 2,
                      child: _paymentHeading(context, 'AMOUNT'),
                    ),
                    Expanded(
                      flex: 2,
                      child: _paymentHeading(context, 'PAYMENT STATUS'),
                    ),
                    SizedBox(
                      width: 120,
                      child: _paymentHeading(context, 'ACTION'),
                    ),
                  ],
                ),
              ),
            for (var index = 0; index < payments.length; index++) ...[
              _PaymentRegisterRow(
                payment: payments[index],
                orderInfo: orderInfoFor(payments[index]),
                onReceiptTap: onReceiptTap,
              ),
              if (index < payments.length - 1)
                Divider(
                  height: 1,
                  color: colors.outlineVariant.withValues(alpha: .6),
                ),
            ],
          ],
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    totalCount == 0
                        ? 'No payment records'
                        : 'Showing ${start + 1} to ${start + payments.length} of $totalCount records',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Previous page',
                  visualDensity: VisualDensity.compact,
                  onPressed: page > 0 ? () => onPageChanged(page - 1) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                if (pageCount > 0)
                  Text(
                    '${page + 1} / $pageCount',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                IconButton(
                  tooltip: 'Next page',
                  visualDensity: VisualDensity.compact,
                  onPressed: page + 1 < pageCount
                      ? () => onPageChanged(page + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _paymentHeading(BuildContext context, String label) => Text(
    label,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontSize: 9,
      fontWeight: FontWeight.w800,
      letterSpacing: .35,
    ),
  );

  bool _inSelectedPeriod(PaymentRecord payment) {
    return _isWithinPaymentPeriod(payment.createdAt, period, selectedDate);
  }

  DateTime get _periodStart => switch (period) {
    _PaymentPeriod.day => DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    ),
    _PaymentPeriod.week => DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    ).subtract(Duration(days: selectedDate.weekday - 1)),
    _PaymentPeriod.month => DateTime(selectedDate.year, selectedDate.month),
    _PaymentPeriod.year => DateTime(selectedDate.year),
  };

  String get _paymentPeriodLabel => switch (period) {
    _PaymentPeriod.day => 'day',
    _PaymentPeriod.week => 'week',
    _PaymentPeriod.month => 'month',
    _PaymentPeriod.year => 'year',
  };

  String get _dateLabel {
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
    if (period == _PaymentPeriod.day) {
      return '${months[selectedDate.month - 1]} ${selectedDate.day}, ${selectedDate.year}';
    }
    if (period == _PaymentPeriod.month) {
      return '${months[selectedDate.month - 1]} ${selectedDate.year}';
    }
    if (period == _PaymentPeriod.year) {
      return '${selectedDate.year}';
    }
    final end = _periodStart.add(const Duration(days: 6));
    final startLabel = '${months[_periodStart.month - 1]} ${_periodStart.day}';
    final endLabel = '${months[end.month - 1]} ${end.day}';
    if (_periodStart.year != end.year) {
      return '$startLabel, ${_periodStart.year} - $endLabel, ${end.year}';
    }
    if (_periodStart.month == end.month) {
      return '$startLabel - ${end.day}, ${end.year}';
    }
    return '$startLabel - $endLabel, ${end.year}';
  }
}

class _PaymentOrderInfo {
  const _PaymentOrderInfo({
    required this.customerName,
    required this.model,
    required this.imageUrl,
  });

  final String customerName;
  final String model;
  final String? imageUrl;
}

class _PaymentRegisterRow extends StatelessWidget {
  const _PaymentRegisterRow({
    required this.payment,
    required this.orderInfo,
    required this.onReceiptTap,
  });

  final PaymentRecord payment;
  final Future<_PaymentOrderInfo> orderInfo;
  final ValueChanged<PaymentRecord> onReceiptTap;

  @override
  Widget build(BuildContext context) => FutureBuilder<_PaymentOrderInfo>(
    future: orderInfo,
    builder: (context, snapshot) {
      final details = snapshot.data;
      final colors = Theme.of(context).colorScheme;
      final statusColor = _paymentColor(payment.status);
      final compact = MediaQuery.sizeOf(context).width < 850;
      final imageUrl = details?.imageUrl ?? payment.imageUrl;
      final customerName =
          details?.customerName ??
          (snapshot.hasError
              ? 'Customer details unavailable'
              : payment.customerName.isEmpty
              ? 'Loading customer…'
              : payment.customerName);
      final productName =
          details?.model ??
          (snapshot.hasError
              ? 'Product details unavailable'
              : payment.model.isEmpty
              ? 'Loading product…'
              : payment.model);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: ProductImage(
                image: imageUrl ?? '',
                width: 42,
                height: 42,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: compact ? 5 : 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Order #${payment.orderId}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    customerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (!compact && productName.isNotEmpty)
                    Text(
                      productName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 9,
                      ),
                    ),
                ],
              ),
            ),
            if (!compact) ...[
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _orderDateLabel(payment.createdAt),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10),
                    ),
                    if (payment.createdAt != null)
                      Text(
                        _paymentTimeLabel(payment.createdAt!),
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 9,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  payment.paymentMethod,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10),
                ),
              ),
            ] else
              Expanded(
                flex: 2,
                child: Text(
                  payment.paymentMethod,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.onSurfaceVariant, fontSize: 9),
                ),
              ),
            Expanded(
              flex: compact ? 2 : 2,
              child: Text(
                '₱${payment.amount.toStringAsFixed(2)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (compact)
              SizedBox(
                width: 80,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _StatusBadge(label: payment.status, color: statusColor),
                    const SizedBox(height: 3),
                    IconButton(
                      tooltip: 'View payment details',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onReceiptTap(payment),
                      icon: const Icon(Icons.visibility_outlined, size: 17),
                    ),
                  ],
                ),
              )
            else ...[
              Expanded(
                flex: 2,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _StatusBadge(
                    label: payment.status,
                    color: statusColor,
                  ),
                ),
              ),
              SizedBox(
                width: 120,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => onReceiptTap(payment),
                    icon: const Icon(Icons.visibility_outlined, size: 15),
                    label: const Text('View details'),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}

String _paymentTimeLabel(DateTime date) {
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${date.hour >= 12 ? 'PM' : 'AM'}';
}

class _PaymentRevenueChart extends StatelessWidget {
  const _PaymentRevenueChart({
    required this.payments,
    required this.period,
    required this.selectedDate,
    required this.onPeriodChanged,
  });

  final List<PaymentRecord> payments;
  final _PaymentPeriod period;
  final DateTime selectedDate;
  final ValueChanged<_PaymentPeriod> onPeriodChanged;

  @override
  Widget build(BuildContext context) {
    final values = List<double>.filled(_bucketCount, 0);
    for (final payment in payments) {
      if (!payment.isSuccessful || payment.createdAt == null) continue;
      final date = payment.createdAt!;
      final index = switch (period) {
        _PaymentPeriod.day => date.hour,
        _PaymentPeriod.week => (date.difference(_startOfWeek).inDays).clamp(
          0,
          6,
        ),
        _PaymentPeriod.month => date.day - 1,
        _PaymentPeriod.year => date.month - 1,
      };
      if (index >= 0 && index < values.length) values[index] += payment.amount;
    }
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.trending_up_rounded, color: colors.primary, size: 19),
              const SizedBox(width: 9),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Payment revenue',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      'Successful payment totals',
                      style: TextStyle(fontSize: 10, color: Color(0xFF75869A)),
                    ),
                  ],
                ),
              ),
              for (final value in _PaymentPeriod.values)
                Padding(
                  padding: const EdgeInsets.only(left: 5),
                  child: _RevenuePeriodButton(
                    period: value,
                    selected: period == value,
                    onTap: () => onPeriodChanged(value),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 128,
            width: double.infinity,
            child: CustomPaint(
              painter: _PaymentRevenuePainter(
                values: values,
                lineColor: colors.primary,
                gridColor: colors.outlineVariant.withValues(alpha: .7),
                fillColor: colors.primary.withValues(alpha: .10),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: _chartLabels(context),
          ),
        ],
      ),
    );
  }

  int get _bucketCount => switch (period) {
    _PaymentPeriod.day => 24,
    _PaymentPeriod.week => 7,
    _PaymentPeriod.month => DateTime(
      selectedDate.year,
      selectedDate.month + 1,
      0,
    ).day,
    _PaymentPeriod.year => 12,
  };

  DateTime get _startOfWeek {
    final date = selectedDate;
    return DateTime(
      date.year,
      date.month,
      date.day,
    ).subtract(Duration(days: date.weekday - 1));
  }

  List<Widget> _chartLabels(BuildContext context) {
    final count = _bucketCount;
    final indexes = count <= 7
        ? List<int>.generate(count, (index) => index)
        : [
            0,
            (count * .25).round(),
            (count * .5).round(),
            (count * .75).round(),
            count - 1,
          ];
    return [
      for (final index in indexes)
        Text(
          _labelFor(index),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 8,
          ),
        ),
    ];
  }

  String _labelFor(int index) => switch (period) {
    _PaymentPeriod.day => '${index.toString().padLeft(2, '0')}:00',
    _PaymentPeriod.week => [
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ][index],
    _PaymentPeriod.month => 'Day ${index + 1}',
    _PaymentPeriod.year => [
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
    ][index],
  };
}

class _RevenuePeriodButton extends StatelessWidget {
  const _RevenuePeriodButton({
    required this.period,
    required this.selected,
    required this.onTap,
  });

  final _PaymentPeriod period;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = switch (period) {
      _PaymentPeriod.day => 'Day',
      _PaymentPeriod.week => '7D',
      _PaymentPeriod.month => 'Month',
      _PaymentPeriod.year => 'Year',
    };
    final colors = Theme.of(context).colorScheme;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(36, 30),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        backgroundColor: selected ? colors.primary : colors.surface,
        foregroundColor: selected ? colors.onPrimary : colors.onSurfaceVariant,
        side: BorderSide(
          color: selected ? colors.primary : colors.outlineVariant,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700),
      ),
      child: Text(label),
    );
  }
}

class _PaymentRevenuePainter extends CustomPainter {
  const _PaymentRevenuePainter({
    required this.values,
    required this.lineColor,
    required this.gridColor,
    required this.fillColor,
  });

  final List<double> values;
  final Color lineColor;
  final Color gridColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 8.0;
    final chart = Rect.fromLTWH(
      inset,
      inset,
      size.width - inset * 2,
      size.height - inset * 2,
    );
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var row = 0; row < 4; row++) {
      final y = chart.top + chart.height * row / 3;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), grid);
    }
    if (values.isEmpty) return;
    final maxValue = values.fold<double>(
      0,
      (max, value) => value > max ? value : max,
    );
    final points = <Offset>[];
    for (var index = 0; index < values.length; index++) {
      final x = values.length == 1
          ? chart.center.dx
          : chart.left + chart.width * index / (values.length - 1);
      final ratio = maxValue <= 0 ? .08 : values[index] / maxValue;
      points.add(Offset(x, chart.bottom - ratio * chart.height));
    }
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      line.lineTo(point.dx, point.dy);
    }
    final area = Path.from(line)
      ..lineTo(points.last.dx, chart.bottom)
      ..lineTo(points.first.dx, chart.bottom)
      ..close();
    canvas.drawPath(area, Paint()..color = fillColor);
    canvas.drawPath(
      line,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    for (final point in points) {
      canvas.drawCircle(point, 2.5, Paint()..color = lineColor);
    }
  }

  @override
  bool shouldRepaint(covariant _PaymentRevenuePainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.fillColor != fillColor;
}

class _CategorySale {
  const _CategorySale(this.category, this.quantity);
  final String category;
  final int quantity;
}

class _PaymentReceiptDialog extends StatelessWidget {
  const _PaymentReceiptDialog({
    required this.payment,
    required this.modelFuture,
  });
  final PaymentRecord payment;
  final Future<String> modelFuture;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Payment receipt'),
    content: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ReceiptLine(label: 'Order number', value: payment.orderId),
          _ReceiptLine(label: 'Payment method', value: payment.paymentMethod),
          _ReceiptLine(
            label: 'Amount',
            value: '₱${payment.amount.toStringAsFixed(2)}',
          ),
          _ReceiptLine(label: 'Status', value: payment.status),
          FutureBuilder<String>(
            future: modelFuture,
            builder: (context, snapshot) => _ReceiptLine(
              label: 'Item model',
              value: snapshot.data ?? 'Loading…',
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}

class _ReceiptLine extends StatelessWidget {
  const _ReceiptLine({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 118,
          child: Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class _EmptyPayments extends StatelessWidget {
  const _EmptyPayments();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 52, horizontal: 20),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        Icon(
          Icons.payments_outlined,
          size: 42,
          color: Theme.of(context).colorScheme.primary,
        ),
        SizedBox(height: 12),
        Text(
          'No payment records yet',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        SizedBox(height: 6),
        Text(
          'Payment records will appear here with new orders.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey),
        ),
      ],
    ),
  );
}

class _PaymentMessage extends StatelessWidget {
  const _PaymentMessage(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Text(message, textAlign: TextAlign.center),
  );
}
