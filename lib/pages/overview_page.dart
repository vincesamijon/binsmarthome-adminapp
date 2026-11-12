import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/shared.dart';

class OverviewPage extends StatelessWidget {
  const OverviewPage({
    super.key,
    required this.onNavigate,
    required this.displayName,
    this.authClient,
  });
  final ValueChanged<int> onNavigate;
  final String displayName;
  final SupabaseClient? authClient;
  @override
  Widget build(BuildContext context) {
    if (authClient == null) {
      return _OverviewContent(displayName: displayName, onNavigate: onNavigate);
    }
    return FutureBuilder<_OverviewData>(
      future: _OverviewData.load(authClient!),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const PageFrame(
            title: 'Store overview',
            subtitle: 'A live view of your store operations.',
            child: _OverviewMessage(
              'Unable to load overview data from the database.',
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(40),
              child: CircularProgressIndicator(),
            ),
          );
        }
        return _OverviewContent(
          data: snapshot.data!,
          displayName: displayName,
          onNavigate: onNavigate,
        );
      },
    );
  }
}

class _OverviewContent extends StatelessWidget {
  const _OverviewContent({
    required this.displayName,
    required this.onNavigate,
    this.data,
  });

  final _OverviewData? data;
  final String displayName;
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final overview = data ?? _OverviewData.empty();
    final now = DateTime.now();
    final weekday = const [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ][now.weekday - 1];
    final month = const [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ][now.month - 1];
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 600;
        final wideDashboard = constraints.maxWidth >= 1050;
        return SingleChildScrollView(
          padding: EdgeInsets.all(narrow ? 16 : 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1280),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _OverviewWelcome(
                    displayName: displayName,
                    date: '$weekday, $month ${now.day}',
                    onOpenOrders: () => onNavigate(3),
                  ),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, metricConstraints) {
                      final columns = metricConstraints.maxWidth >= 920
                          ? 4
                          : metricConstraints.maxWidth >= 520
                          ? 2
                          : 1;
                      final metrics = [
                        _DashboardMetric(
                          'Total Orders',
                          overview.value(overview.weekOrderCount),
                          'Last 7 days',
                          Icons.shopping_cart_outlined,
                          const Color(0xFF2878EF),
                          overview.orderTrend,
                        ),
                        _DashboardMetric(
                          'Total Products',
                          overview.value(overview.productCount),
                          'In your catalog',
                          Icons.inventory_2_outlined,
                          const Color(0xFF6D70F5),
                          null,
                        ),
                        _DashboardMetric(
                          'Customers',
                          overview.value(overview.customerCount),
                          'With successful purchases',
                          Icons.people_alt_outlined,
                          const Color(0xFF9B59D0),
                          null,
                        ),
                        _DashboardMetric(
                          'Total Revenue',
                          overview.connected
                              ? overview.currency(overview.weekRevenue)
                              : '—',
                          'Delivered orders · last 7 days',
                          Icons.payments_outlined,
                          const Color(0xFF13A98D),
                          overview.revenueTrend,
                        ),
                      ];
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: metrics.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          mainAxisExtent: narrow ? 112 : 124,
                        ),
                        itemBuilder: (context, index) =>
                            _DashboardMetricCard(metric: metrics[index]),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  if (wideDashboard)
                    Column(
                      children: [
                        SizedBox(
                          height: 250,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                flex: 5,
                                child: _RevenueChartCard(
                                  data: overview,
                                  expand: true,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 4,
                                child: _OrderStatusCard(
                                  data: overview,
                                  expand: true,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 4,
                                child: _QuickActionsCard(
                                  onNavigate: onNavigate,
                                  expand: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                flex: 9,
                                child: _SoldProductsCard(
                                  products: overview.soldProducts,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 4,
                                child: _RecentOrdersCard(
                                  data: overview,
                                  onViewAll: () => onNavigate(3),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  else ...[
                    if (constraints.maxWidth >= 680)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _RevenueChartCard(data: overview)),
                          const SizedBox(width: 12),
                          Expanded(child: _OrderStatusCard(data: overview)),
                        ],
                      )
                    else ...[
                      _RevenueChartCard(data: overview),
                      const SizedBox(height: 12),
                      _OrderStatusCard(data: overview),
                    ],
                    const SizedBox(height: 12),
                    _SoldProductsCard(products: overview.soldProducts),
                    const SizedBox(height: 12),
                    _QuickActionsCard(onNavigate: onNavigate),
                    const SizedBox(height: 12),
                    _RecentOrdersCard(
                      data: overview,
                      onViewAll: () => onNavigate(3),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OverviewWelcome extends StatelessWidget {
  const _OverviewWelcome({
    required this.displayName,
    required this.date,
    required this.onOpenOrders,
  });

  final String displayName;
  final String date;
  final VoidCallback onOpenOrders;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(colors.primary, colors.surface, .18)!,
            Color.lerp(colors.primary, colors.secondary, .14)!,
            Color.lerp(colors.primary, colors.surface, .08)!,
          ],
        ),
        border: Border.all(
          color: colors.primary.withValues(alpha: .16),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: colors.onPrimary.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.waving_hand_outlined,
              color: colors.onPrimary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Good morning, $displayName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onPrimary,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Here’s what’s happening in your store · $date',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onPrimary.withValues(alpha: .8),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          IconButton(
            tooltip: 'Open orders',
            onPressed: onOpenOrders,
            icon: Icon(
              Icons.arrow_forward_rounded,
              color: colors.onPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardMetric {
  const _DashboardMetric(
    this.label,
    this.value,
    this.caption,
    this.icon,
    this.color,
    this.trend,
  );

  final String label;
  final String value;
  final String caption;
  final IconData icon;
  final Color color;
  final String? trend;
}

class _DashboardMetricCard extends StatelessWidget {
  const _DashboardMetricCard({required this.metric});

  final _DashboardMetric metric;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .7)),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: .035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: metric.color.withValues(alpha: .11),
              shape: BoxShape.circle,
            ),
            child: Icon(metric.icon, color: metric.color, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  metric.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    metric.value,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  metric.trend == null
                      ? metric.caption
                      : '${metric.trend} vs previous 7 days',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: metric.trend != null && metric.trend!.startsWith('↑')
                        ? const Color(0xFF159B77)
                        : colors.onSurfaceVariant,
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardPanel extends StatelessWidget {
  const _DashboardPanel({
    required this.title,
    required this.icon,
    required this.child,
    this.trailing,
    this.expandContent = false,
    this.panelKey,
    this.padding = const EdgeInsets.all(16),
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;
  final bool expandContent;
  final Key? panelKey;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: panelKey,
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .7)),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: .035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          if (expandContent) Expanded(child: child) else child,
        ],
      ),
    );
  }
}

class _RevenueChartCard extends StatelessWidget {
  const _RevenueChartCard({required this.data, this.expand = false});

  final _OverviewData data;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final chart = data.connected && data.dailyRevenue.isNotEmpty
        ? CustomPaint(
            painter: _RevenueChartPainter(
              values: data.dailyRevenue.map((day) => day.amount).toList(),
              lineColor: colors.primary,
              gridColor: colors.outlineVariant.withValues(alpha: .65),
              fillColor: colors.primary.withValues(alpha: .12),
            ),
          )
        : Center(
            child: Text(
              'Revenue chart will appear when data is available.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
            ),
          );
    final labels = LayoutBuilder(
      builder: (context, constraints) {
        if (data.dailyRevenue.isEmpty) return const SizedBox.shrink();
        return Row(
          children: data.dailyRevenue
              .map(
                (day) => Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        day.label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 9,
                        ),
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
    return _DashboardPanel(
      title: 'Revenue overview',
      icon: Icons.bar_chart_rounded,
      expandContent: expand,
      trailing: Text(
        'Last 7 days',
        style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            data.connected
                ? data.currency(data.weekRevenue)
                : 'Connect database',
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (expand) ...[
            const SizedBox(height: 8),
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: SizedBox(width: double.infinity, child: chart),
                  ),
                  const SizedBox(height: 4),
                  labels,
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 12),
            SizedBox(height: 130, width: double.infinity, child: chart),
            const SizedBox(height: 8),
            labels,
          ],
        ],
      ),
    );
  }
}

class _RevenueChartPainter extends CustomPainter {
  const _RevenueChartPainter({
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
    const inset = 6.0;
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
    final maxValue = values.fold<double>(0, (a, b) => a > b ? a : b);
    final points = <Offset>[];
    for (var index = 0; index < values.length; index++) {
      final x = values.length == 1
          ? chart.center.dx
          : chart.left + chart.width * index / (values.length - 1);
      final ratio = maxValue <= 0 ? .5 : values[index] / maxValue;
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
        ..strokeWidth = 2.3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (final point in points) {
      canvas.drawCircle(point, 3, Paint()..color = lineColor);
    }
  }

  @override
  bool shouldRepaint(covariant _RevenueChartPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.fillColor != fillColor;
}

class _OrderStatusCard extends StatelessWidget {
  const _OrderStatusCard({required this.data, this.expand = false});

  final _OverviewData data;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = data.orderStatuses.entries.toList();
    final total = data.orderCount;
    return _DashboardPanel(
      title: 'Order status',
      icon: Icons.verified_outlined,
      panelKey: const ValueKey('overview-order-status-card'),
      expandContent: expand,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 116,
                  height: 116,
                  child: CustomPaint(
                    painter: _OrderStatusPainter(
                      values: rows.map((entry) => entry.value).toList(),
                      colors: _statusColors,
                      trackColor: colors.surfaceContainerHighest,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            data.value(total),
                            style: TextStyle(
                              color: colors.onSurface,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Total orders',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 9,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    children: [
                      for (var index = 0; index < rows.length; index++)
                        _StatusLegendRow(
                          status: rows[index].key,
                          count: rows[index].value,
                          total: total,
                          color: _statusColors[index],
                        ),
                      if (rows.isEmpty)
                        Text(
                          'No orders recorded yet.',
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

const _statusColors = [
  Color(0xFF2878EF),
  Color(0xFF65A8FF),
  Color(0xFF24BFA1),
  Color(0xFFF5AA4A),
  Color(0xFF8358EF),
  Color(0xFFE56B76),
  Color(0xFF9AA5B1),
];

class _OrderStatusPainter extends CustomPainter {
  const _OrderStatusPainter({
    required this.values,
    required this.colors,
    required this.trackColor,
  });

  final List<int> values;
  final List<Color> colors;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - 10) / 2;
    const strokeWidth = 13.0;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawArc(rect, 0, 2 * 3.141592653589793, false, track);
    final total = values.fold<int>(0, (sum, value) => sum + value);
    if (total == 0) return;
    var start = -3.141592653589793 / 2;
    for (var index = 0; index < values.length; index++) {
      if (values[index] == 0) continue;
      final sweep = 2 * 3.141592653589793 * values[index] / total;
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..color = colors[index]
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.butt,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _OrderStatusPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.colors != colors ||
      oldDelegate.trackColor != trackColor;
}

class _StatusLegendRow extends StatelessWidget {
  const _StatusLegendRow({
    required this.status,
    required this.count,
    required this.total,
    required this.color,
  });

  final String status;
  final int count;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final share = total == 0 ? 0 : (count * 100 / total).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.onSurface, fontSize: 9),
            ),
          ),
          Text(
            '$count',
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 5),
          SizedBox(
            width: 29,
            child: Text(
              '$share%',
              textAlign: TextAlign.right,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 8),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionsCard extends StatelessWidget {
  const _QuickActionsCard({required this.onNavigate, this.expand = false});

  final ValueChanged<int> onNavigate;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return _DashboardPanel(
      title: 'Quick actions',
      icon: Icons.bolt_rounded,
      padding: const EdgeInsets.all(15),
      panelKey: const ValueKey('overview-quick-actions-card'),
      expandContent: expand,
      child: GridView.count(
        crossAxisCount: 2,
        shrinkWrap: !expand,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 2.25,
        children: [
          _QuickActionButton(
            label: 'Add product',
            icon: Icons.add_box_outlined,
            onPressed: () => onNavigate(1),
          ),
          _QuickActionButton(
            label: 'View orders',
            icon: Icons.receipt_long_outlined,
            onPressed: () => onNavigate(3),
          ),
          _QuickActionButton(
            label: 'Inventory',
            icon: Icons.warehouse_outlined,
            onPressed: () => onNavigate(2),
          ),
          _QuickActionButton(
            label: 'Reports',
            icon: Icons.analytics_outlined,
            onPressed: () => onNavigate(6),
          ),
        ],
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .8)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 15, color: colors.primary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.onSurface, fontSize: 9),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentOrdersCard extends StatelessWidget {
  const _RecentOrdersCard({required this.data, required this.onViewAll});

  final _OverviewData data;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _DashboardPanel(
      title: 'Recent orders',
      icon: Icons.schedule_rounded,
      padding: const EdgeInsets.all(15),
      panelKey: const ValueKey('overview-recent-orders-card'),
      trailing: TextButton(
        onPressed: onViewAll,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: const Text('View all', style: TextStyle(fontSize: 10)),
      ),
      child: data.recentOrders.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                data.connected
                    ? 'No orders recorded yet.'
                    : 'Connect to the database to view recent orders.',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
              ),
            )
          : Column(
              children: [
                for (var index = 0; index < data.recentOrders.length; index++)
                  _RecentOrderRow(
                    order: data.recentOrders[index],
                    isLast: index == data.recentOrders.length - 1,
                  ),
              ],
            ),
    );
  }
}

class _RecentOrderRow extends StatelessWidget {
  const _RecentOrderRow({required this.order, required this.isLast});

  final _OverviewOrder order;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final statusColor = _orderStatusColor(order.status);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 31,
                height: 31,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: .11),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.shopping_bag_outlined,
                  size: 16,
                  color: statusColor,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.orderId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${order.customerName} · ${order.status} · ${order.dateLabel}',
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
              const SizedBox(width: 5),
              Text(
                order.amountLabel,
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        if (!isLast) Divider(height: 1, color: colors.outlineVariant),
      ],
    );
  }
}

Color _orderStatusColor(String status) => switch (status.toLowerCase()) {
  'pending' => const Color(0xFFF1A33B),
  'processing' => const Color(0xFF3988E8),
  'shipped' || 'out for delivery' => const Color(0xFF8057D8),
  'delivered' => const Color(0xFF1FA87D),
  'cancelled' => const Color(0xFFD65A62),
  _ => const Color(0xFF8794A3),
};

class _OverviewMessage extends StatelessWidget {
  const _OverviewMessage(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Text(message, textAlign: TextAlign.center),
  );
}

class _SoldProductsCard extends StatelessWidget {
  const _SoldProductsCard({required this.products});
  final List<_SoldProduct> products;

  @override
  Widget build(BuildContext context) => MetallicPanel(
    key: const ValueKey('overview-top-selling-card'),
    watermark: Icons.shopping_bag_outlined,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Top selling products',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              'Top ${products.length}',
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          'Ranked by paid units sold · current catalog stock',
          style: TextStyle(color: Colors.grey[600], fontSize: 11),
        ),
        const SizedBox(height: 12),
        if (products.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 22),
            child: Center(child: Text('No paid product sales yet.')),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Row(
              children: [
                const SizedBox(width: 38),
                const SizedBox(width: 40),
                const Expanded(child: Text('PRODUCT')),
                SizedBox(
                  width: 74,
                  child: Text('SOLD', textAlign: TextAlign.right),
                ),
                SizedBox(
                  width: 74,
                  child: Text('STOCK', textAlign: TextAlign.right),
                ),
              ],
            ),
          ),
          for (var index = 0; index < products.length; index++)
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 38,
                        child: Text(
                          '${index + 1}'.padLeft(2, '0'),
                          style: TextStyle(
                            color: Colors.grey[500],
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      const SizedBox(width: 40),
                      Expanded(
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: _SoldProductThumbnail(
                                imageUrl: products[index].imageUrl,
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                products[index].name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 74,
                        child: Text(
                          '${products[index].sales}',
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      SizedBox(
                        width: 74,
                        child: Text(
                          products[index].stock?.toString() ?? '—',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: Colors.grey[700],
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (index != products.length - 1) const Divider(height: 1),
              ],
            ),
        ],
      ],
    ),
  );
}

class _SoldProductThumbnail extends StatelessWidget {
  const _SoldProductThumbnail({required this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final url = imageUrl?.trim() ?? '';
    final hasImage = url.startsWith('https://') || url.startsWith('http://');
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: .08),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .7)),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasImage
          ? Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Icon(
                Icons.inventory_2_outlined,
                size: 18,
                color: colors.primary,
              ),
            )
          : Icon(Icons.inventory_2_outlined, size: 18, color: colors.primary),
    );
  }
}

class _OverviewData {
  const _OverviewData({
    required this.connected,
    required this.weekRevenue,
    required this.weekOrderCount,
    required this.orderCount,
    required this.productCount,
    required this.customerCount,
    required this.dailyRevenue,
    required this.orderStatuses,
    required this.recentOrders,
    required this.soldProducts,
    required this.orderTrend,
    required this.revenueTrend,
  });

  factory _OverviewData.empty() => const _OverviewData(
    connected: false,
    weekRevenue: 0,
    weekOrderCount: 0,
    orderCount: 0,
    productCount: 0,
    customerCount: 0,
    dailyRevenue: [],
    orderStatuses: {},
    recentOrders: [],
    soldProducts: [],
    orderTrend: null,
    revenueTrend: null,
  );

  final bool connected;
  final double weekRevenue;
  final int weekOrderCount;
  final int orderCount;
  final int productCount;
  final int customerCount;
  final List<_DailyRevenue> dailyRevenue;
  final Map<String, int> orderStatuses;
  final List<_OverviewOrder> recentOrders;
  final List<_SoldProduct> soldProducts;
  final String? orderTrend;
  final String? revenueTrend;

  String value(int amount) => connected ? '$amount' : '—';

  String currency(double amount) =>
      '₱${amount.toStringAsFixed(2).replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+(?!\d))'), (_) => ',')}';

  static Future<_OverviewData> load(SupabaseClient client) async {
    final results = await Future.wait([
      client.from('orders').select(),
      client.from('products').select('id, model, stock, image_url'),
    ]);
    final orders = (results[0] as List).cast<Map<String, dynamic>>();
    final products = (results[1] as List).cast<Map<String, dynamic>>();
    final today = DateTime.now();
    final todayStart = DateTime(today.year, today.month, today.day);
    final weekStart = todayStart.subtract(const Duration(days: 6));
    final previousWeekStart = weekStart.subtract(const Duration(days: 7));
    final tomorrow = todayStart.add(const Duration(days: 1));
    final productSales = <String, _SoldProduct>{};
    final customers = <String>{};
    final productRows = {
      for (final product in products)
        if (product['id'] != null) product['id'].toString(): product,
    };
    final statusCounts = <String, int>{};
    final dailyRevenue = List<double>.filled(7, 0);
    var weekRevenue = 0.0;
    var previousRevenue = 0.0;
    var weekOrderCount = 0;
    var previousOrderCount = 0;
    final recentOrders = <_OverviewOrder>[];

    for (final row in orders) {
      final status = _overviewStatus(row['status']);
      statusCounts[status] = (statusCounts[status] ?? 0) + 1;
      final date = DateTime.tryParse(
        (row['created_at'] ?? '').toString(),
      )?.toLocal();

      if (date != null) {
        if (!date.isBefore(weekStart) && date.isBefore(tomorrow)) {
          weekOrderCount++;
        } else if (!date.isBefore(previousWeekStart) &&
            date.isBefore(weekStart)) {
          previousOrderCount++;
        }
      }

      final orderId = (row['order_id'] ?? row['id'] ?? 'Order').toString();
      final customerName = (row['customer_name'] ?? 'Customer')
          .toString()
          .trim();
      recentOrders.add(
        _OverviewOrder(
          orderId: orderId,
          customerName: customerName.isEmpty ? 'Customer' : customerName,
          status: status,
          amount: _overviewNumber(row['total_amount']),
          createdAt: date,
        ),
      );

      if (_isDeliveredOrder(row) && date != null) {
        final amount = _overviewNumber(row['total_amount']);
        if (!date.isBefore(weekStart) && date.isBefore(tomorrow)) {
          weekRevenue += amount;
          final localDay = DateTime.utc(date.year, date.month, date.day);
          final firstDay = DateTime.utc(
            weekStart.year,
            weekStart.month,
            weekStart.day,
          );
          final dayIndex = localDay.difference(firstDay).inDays;
          if (dayIndex >= 0 && dayIndex < dailyRevenue.length) {
            dailyRevenue[dayIndex] += amount;
          }
        } else if (!date.isBefore(previousWeekStart) &&
            date.isBefore(weekStart)) {
          previousRevenue += amount;
        }
      }
      if (!_isPaidOrder(row)) continue;
      final customer = (row['customer_name'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      final userId = row['user_id']?.toString().trim();
      if (userId?.isNotEmpty == true) {
        customers.add('user:$userId');
      } else if (customer.isNotEmpty) {
        customers.add('name:$customer');
      }
      final productId = _overviewProductId(row);
      final product = productRows[productId];
      final name = (product?['model'] ?? _overviewProductName(row)).toString();
      final imageUrl =
          _overviewImage(product?['image_url']) ?? _overviewProductImage(row);
      final key = productId ?? name.toLowerCase();
      final soldProduct = productSales.putIfAbsent(
        key,
        () => _SoldProduct(
          name,
          stock: (product?['stock'] as num?)?.toInt(),
          imageUrl: imageUrl,
        ),
      );
      soldProduct.sales += _overviewQuantity(row);
    }

    recentOrders.sort((a, b) {
      if (a.createdAt == null) return b.createdAt == null ? 0 : 1;
      if (b.createdAt == null) return -1;
      return b.createdAt!.compareTo(a.createdAt!);
    });
    final soldProducts = productSales.values.toList()
      ..sort((a, b) {
        final bySales = b.sales.compareTo(a.sales);
        return bySales != 0 ? bySales : a.name.compareTo(b.name);
      });
    const statusOrder = [
      'Pending',
      'Processing',
      'Shipped',
      'Out for Delivery',
      'Delivered',
      'Cancelled',
      'Other',
    ];
    final orderedStatuses = <String, int>{
      for (final status in statusOrder)
        if ((statusCounts[status] ?? 0) > 0) status: statusCounts[status]!,
    };
    final dailyData = List.generate(7, (index) {
      final day = weekStart.add(Duration(days: index));
      return _DailyRevenue(
        label: '${day.month}/${day.day}',
        amount: dailyRevenue[index],
      );
    });
    return _OverviewData(
      connected: true,
      weekRevenue: weekRevenue,
      weekOrderCount: weekOrderCount,
      orderCount: orders.length,
      productCount: products.length,
      customerCount: customers.length,
      dailyRevenue: dailyData,
      orderStatuses: orderedStatuses,
      recentOrders: recentOrders.take(5).toList(),
      soldProducts: soldProducts.take(4).toList(),
      orderTrend: _trendLabel(weekOrderCount, previousOrderCount),
      revenueTrend: _trendLabel(weekRevenue, previousRevenue),
    );
  }

  static bool _isDeliveredOrder(Map<String, dynamic> row) =>
      _overviewStatus(row['status']) == 'Delivered';

  static bool _isPaidOrder(Map<String, dynamic> row) {
    final payment = (row['payment_status'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    return const [
          'paid',
          'completed',
          'successful',
          'success',
          'succeeded',
        ].contains(payment) &&
        _overviewStatus(row['status']) != 'Cancelled';
  }
}

String? _overviewImage(dynamic value) {
  final image = value?.toString().trim() ?? '';
  return image.startsWith('https://') || image.startsWith('http://')
      ? image
      : null;
}

String? _overviewProductImage(Map<String, dynamic> row) {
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
    final image = _overviewImage(value);
    if (image != null) return image;
  }
  return null;
}

String _overviewStatus(dynamic value) {
  final raw = (value ?? '').toString().trim().toLowerCase();
  return switch (raw) {
    'pending' => 'Pending',
    'processing' => 'Processing',
    'shipped' => 'Shipped',
    'out for delivery' => 'Out for Delivery',
    'delivered' => 'Delivered',
    'cancelled' || 'canceled' => 'Cancelled',
    _ => 'Other',
  };
}

double _overviewNumber(dynamic value) => value is num
    ? value.toDouble()
    : double.tryParse(value?.toString() ?? '') ?? 0;

int _overviewQuantity(Map<String, dynamic> row) {
  final value = row['quantity'] ?? row['qty'];
  final quantity = value is num
      ? value.toInt()
      : int.tryParse(value?.toString() ?? '') ?? 1;
  return quantity > 0 ? quantity : 0;
}

String _trendLabel(num current, num previous) {
  if (previous == 0) return current == 0 ? '→ 0%' : '↑ New';
  final percent = ((current - previous) / previous * 100).round().abs();
  if (current == previous) return '→ 0%';
  return '${current > previous ? '↑' : '↓'} $percent%';
}

class _DailyRevenue {
  const _DailyRevenue({required this.label, required this.amount});

  final String label;
  final double amount;
}

class _OverviewOrder {
  const _OverviewOrder({
    required this.orderId,
    required this.customerName,
    required this.status,
    required this.amount,
    required this.createdAt,
  });

  final String orderId;
  final String customerName;
  final String status;
  final double amount;
  final DateTime? createdAt;

  String get amountLabel => '₱${amount.toStringAsFixed(2)}';
  String get dateLabel {
    final date = createdAt;
    if (date == null) return 'Date unavailable';
    return '${date.month}/${date.day}';
  }
}

String? _overviewProductId(Map<String, dynamic> row) {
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

String _overviewProductName(Map<String, dynamic> row) {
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
  return 'Unnamed product';
}

class _SoldProduct {
  _SoldProduct(this.name, {this.stock, this.imageUrl});
  final String name;
  final int? stock;
  final String? imageUrl;
  int sales = 0;
}
