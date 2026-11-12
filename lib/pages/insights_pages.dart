import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'announcements_page.dart';
import 'catalog_pages.dart';
import '../theme.dart';
import '../widgets/banner_manager.dart';
import '../widgets/bouncy_card.dart';
import '../widgets/shared.dart';

enum _ReportPeriod { day, week, month, year }

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, this.authClient});
  final SupabaseClient? authClient;
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  _ReportPeriod period = _ReportPeriod.month;
  DateTime selectedDate = DateTime.now();
  Future<List<Map<String, dynamic>>>? _reportProducts;

  Future<List<Map<String, dynamic>>> _loadReportProducts() async => await widget
      .authClient!
      .from('products')
      .select('id, model, category, price, stock, image_url');

  String get dateLabel {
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
    if (period == _ReportPeriod.day) {
      return '${months[selectedDate.month - 1]} ${selectedDate.day}, ${selectedDate.year}';
    }
    if (period == _ReportPeriod.year) return '${selectedDate.year}';
    if (period == _ReportPeriod.month) {
      return '${months[selectedDate.month - 1]} ${selectedDate.year}';
    }
    final start = selectedDate.subtract(
      Duration(days: selectedDate.weekday - 1),
    );
    final end = start.add(const Duration(days: 6));
    return '${months[start.month - 1]} ${start.day} - ${months[end.month - 1]} ${end.day}, ${end.year}';
  }

  String money(double value) => 'PHP ${value.round()}'.replaceAllMapped(
    RegExp(r'(?<=\d)(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );

  String _chartMoney(double value) {
    if (value >= 1000000) {
      return '₱${(value / 1000000).toStringAsFixed(1)}M';
    }
    if (value >= 10000) {
      return '₱${(value / 1000).toStringAsFixed(0)}k';
    }
    if (value >= 1000) {
      return '₱${(value / 1000).toStringAsFixed(1)}k';
    }
    return '₱${value.toStringAsFixed(value < 100 ? 2 : 0)}';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.authClient == null) {
      return const PageFrame(
        title: 'Reports',
        subtitle: 'See the patterns behind your store performance.',
        child: _ReportsMessage(
          'Connect your database to view revenue reports.',
        ),
      );
    }
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: widget.authClient!
          .from('orders')
          .stream(primaryKey: ['id'])
          .order('created_at', ascending: false),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const PageFrame(
            title: 'Reports',
            subtitle: 'See the patterns behind your store performance.',
            child: _ReportsMessage(
              'Unable to load report data from the orders table.',
            ),
          );
        }
        if (!snapshot.hasData) {
          return const PageFrame(
            title: 'Reports',
            subtitle: 'See the patterns behind your store performance.',
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(),
              ),
            ),
          );
        }
        return FutureBuilder<List<Map<String, dynamic>>>(
          future: _reportProducts ??= _loadReportProducts(),
          builder: (context, productSnapshot) {
            if (productSnapshot.hasError) {
              return const PageFrame(
                title: 'Reports',
                subtitle: 'See the patterns behind your store performance.',
                child: _ReportsMessage(
                  'Unable to load product details for this report.',
                ),
              );
            }
            if (!productSnapshot.hasData) {
              return const PageFrame(
                title: 'Reports',
                subtitle: 'See the patterns behind your store performance.',
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(40),
                    child: CircularProgressIndicator(),
                  ),
                ),
              );
            }
            return _buildReport(
              context,
              _ReportData.fromRows(
                snapshot.data!,
                period,
                selectedDate,
                productSnapshot.data!,
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildReport(BuildContext context, _ReportData report) {
    final colors = Theme.of(context).colorScheme;
    final previousChange = report.previousTotal == 0
        ? null
        : (report.total - report.previousTotal) / report.previousTotal * 100;
    return PageFrame(
      title: 'Reports',
      subtitle:
          'Insights into your sales, inventory, and business performance.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ReportPeriodControls(
            label: dateLabel,
            period: period,
            onPeriodChanged: (value) => setState(() => period = value),
            onPrevious: () => setState(() => selectedDate = _shiftDate(-1)),
            onNext: () => setState(() => selectedDate = _shiftDate(1)),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1000
                  ? 4
                  : constraints.maxWidth >= 560
                  ? 2
                  : 1;
              final spacing = 12.0;
              final width =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              final metrics = [
                _ReportKpi(
                  label: 'Delivered sales',
                  value: _notificationMoney(report.total),
                  change: previousChange,
                  icon: Icons.shopping_cart_outlined,
                  accent: const Color(0xFF1976D2),
                ),
                _ReportKpi(
                  label: 'Total orders',
                  value: '${report.orderCount}',
                  detail: 'in selected period',
                  icon: Icons.inventory_2_outlined,
                  accent: const Color(0xFF0E9F8A),
                ),
                _ReportKpi(
                  label: 'Customers',
                  value: '${report.customerCount}',
                  detail: 'unique customers',
                  icon: Icons.groups_2_outlined,
                  accent: const Color(0xFF8054D9),
                ),
                _ReportKpi(
                  label: 'Total stock value',
                  value: _notificationMoney(report.stockValue),
                  detail: 'current inventory',
                  icon: Icons.inventory_outlined,
                  accent: const Color(0xFFE88B24),
                ),
              ];
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final metric in metrics)
                    SizedBox(width: width, child: metric),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final chart = _ReportSalesPanel(
                report: report,
                period: period,
                dateLabel: dateLabel,
                formatValue: _chartMoney,
              );
              final payments = _ReportPaymentPanel(report: report);
              if (constraints.maxWidth < 760) {
                return Column(
                  children: [
                    SizedBox(height: 300, child: chart),
                    const SizedBox(height: 12),
                    SizedBox(height: 235, child: payments),
                  ],
                );
              }
              return SizedBox(
                height: 300,
                child: Row(
                  children: [
                    Expanded(flex: 7, child: chart),
                    const SizedBox(width: 12),
                    Expanded(flex: 4, child: payments),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final bestSellers = _ReportBestSellerPanel(report: report);
              final categories = _ReportCategoryPanel(report: report);
              final insights = _ReportQuickInsights(
                report: report,
                salesChange: previousChange,
              );
              if (constraints.maxWidth < 920) {
                return Column(
                  children: [
                    SizedBox(height: 255, child: bestSellers),
                    const SizedBox(height: 12),
                    SizedBox(height: 255, child: categories),
                    const SizedBox(height: 12),
                    SizedBox(height: 235, child: insights),
                  ],
                );
              }
              return SizedBox(
                height: 280,
                child: Row(
                  children: [
                    Expanded(flex: 4, child: bestSellers),
                    const SizedBox(width: 12),
                    Expanded(flex: 4, child: categories),
                    const SizedBox(width: 12),
                    Expanded(flex: 3, child: insights),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          _ReportCategoryDetails(report: report, colors: colors),
        ],
      ),
    );
  }

  DateTime _shiftDate(int direction) => switch (period) {
    _ReportPeriod.day => selectedDate.add(Duration(days: direction)),
    _ReportPeriod.week => selectedDate.add(Duration(days: direction * 7)),
    _ReportPeriod.month => DateTime(
      selectedDate.year,
      selectedDate.month + direction,
      selectedDate.day,
    ),
    _ReportPeriod.year => DateTime(
      selectedDate.year + direction,
      selectedDate.month,
      selectedDate.day,
    ),
  };
}

class _ReportKpi extends StatelessWidget {
  const _ReportKpi({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    this.detail,
    this.change,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final String? detail;
  final double? change;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final footnote = change == null
        ? detail ?? 'No comparison available'
        : '${change! >= 0 ? '+' : ''}${change!.toStringAsFixed(1)}% vs previous period';
    return BouncyCard(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .11),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(icon, color: accent, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    footnote,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: change == null
                          ? colors.onSurfaceVariant
                          : change! < 0
                          ? colors.error
                          : const Color(0xFF11856B),
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: colors.outline, size: 20),
          ],
        ),
      ),
    );
  }
}

class _ReportPanel extends StatelessWidget {
  const _ReportPanel({
    required this.title,
    required this.icon,
    required this.child,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return BouncyCard(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: .09),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, color: colors.primary, size: 17),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _ReportSalesPanel extends StatelessWidget {
  const _ReportSalesPanel({
    required this.report,
    required this.period,
    required this.dateLabel,
    required this.formatValue,
  });

  final _ReportData report;
  final _ReportPeriod period;
  final String dateLabel;
  final String Function(double) formatValue;

  @override
  Widget build(BuildContext context) => _ReportPanel(
    title: 'Sales overview',
    icon: Icons.show_chart_rounded,
    subtitle: 'Recorded order value · $dateLabel',
    trailing: Text(
      switch (period) {
        _ReportPeriod.day => 'Hourly',
        _ReportPeriod.week => 'Weekly',
        _ReportPeriod.month => 'Monthly',
        _ReportPeriod.year => 'Yearly',
      },
      style: TextStyle(
        color: Theme.of(context).colorScheme.primary,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    ),
    child: CustomPaint(
      painter: _RevenueChartPainter(
        data: report.values,
        labels: report.labels,
        primaryColor: Theme.of(context).colorScheme.primary,
        textColor: Theme.of(context).colorScheme.onSurfaceVariant,
        formatValue: formatValue,
      ),
      child: const SizedBox.expand(),
    ),
  );
}

class _ReportPaymentPanel extends StatelessWidget {
  const _ReportPaymentPanel({required this.report});
  final _ReportData report;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final total = report.paidCount + report.awaitingCount + report.failedCount;
    const paid = Color(0xFF18B99A);
    const awaiting = Color(0xFFFFB020);
    const failed = Color(0xFFEF4E4E);
    return _ReportPanel(
      title: 'Payment status',
      icon: Icons.credit_card_rounded,
      subtitle: 'Order payment statuses in selected period',
      child: Row(
        children: [
          SizedBox(
            width: 112,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size.square(108),
                  painter: _ReportPaymentPainter(
                    paid: report.paidCount,
                    awaiting: report.awaitingCount,
                    failed: report.failedCount,
                    track: colors.surfaceContainerHighest,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$total',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'orders',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _ReportPaymentLegend(
                  label: 'Paid',
                  count: report.paidCount,
                  total: total,
                  color: paid,
                ),
                const SizedBox(height: 13),
                _ReportPaymentLegend(
                  label: 'Awaiting',
                  count: report.awaitingCount,
                  total: total,
                  color: awaiting,
                ),
                const SizedBox(height: 13),
                _ReportPaymentLegend(
                  label: 'Failed / expired',
                  count: report.failedCount,
                  total: total,
                  color: failed,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportPaymentLegend extends StatelessWidget {
  const _ReportPaymentLegend({
    required this.label,
    required this.count,
    required this.total,
    required this.color,
  });

  final String label;
  final int count;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final percentage = total == 0 ? 0 : (count / total * 100).round();
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
          ),
        ),
        Text(
          '$count',
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 29,
          child: Text(
            '$percentage%',
            textAlign: TextAlign.end,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 9,
            ),
          ),
        ),
      ],
    );
  }
}

class _ReportPaymentPainter extends CustomPainter {
  const _ReportPaymentPainter({
    required this.paid,
    required this.awaiting,
    required this.failed,
    required this.track,
  });

  final int paid;
  final int awaiting;
  final int failed;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 13.0;
    final rect =
        Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    canvas.drawArc(rect, 0, 6.2832, false, paint..color = track);
    final total = paid + awaiting + failed;
    if (total == 0) return;
    const colors = [Color(0xFF18B99A), Color(0xFFFFB020), Color(0xFFEF4E4E)];
    final counts = [paid, awaiting, failed];
    var start = -1.5708;
    for (var i = 0; i < counts.length; i++) {
      final sweep = 6.2832 * counts[i] / total;
      if (sweep > 0) {
        canvas.drawArc(
          rect,
          start,
          sweep - .035,
          false,
          paint..color = colors[i],
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _ReportPaymentPainter oldDelegate) =>
      oldDelegate.paid != paid ||
      oldDelegate.awaiting != awaiting ||
      oldDelegate.failed != failed ||
      oldDelegate.track != track;
}

class _ReportBestSellerPanel extends StatelessWidget {
  const _ReportBestSellerPanel({required this.report});
  final _ReportData report;

  @override
  Widget build(BuildContext context) => _ReportPanel(
    title: 'Best selling products',
    icon: Icons.category_outlined,
    subtitle: 'Ranked by units in selected period',
    child: report.bestSellers.isEmpty
        ? Center(
            child: Text(
              'No product sales recorded in this period.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          )
        : Column(
            children: [
              for (final product in report.bestSellers.take(4))
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: ProductImage(
                            image: product.imageUrl ?? '',
                            width: 38,
                            height: 38,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            product.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '${product.quantity}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          'sold',
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
  );
}

class _ReportCategoryPanel extends StatelessWidget {
  const _ReportCategoryPanel({required this.report});
  final _ReportData report;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return _ReportPanel(
      title: 'Sales by category',
      icon: Icons.donut_large_rounded,
      subtitle: 'Revenue distribution across categories',
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: CustomPaint(
              painter: _CategoryChartPainter(
                background: Theme.of(context).colorScheme.surface,
                categories: report.categories,
                primaryColor: primary,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _CategoryLegend(
              categories: report.categories,
              primaryColor: primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportQuickInsights extends StatelessWidget {
  const _ReportQuickInsights({required this.report, required this.salesChange});

  final _ReportData report;
  final double? salesChange;

  @override
  Widget build(BuildContext context) {
    final bestCategory = report.allCategories.isEmpty
        ? null
        : report.allCategories.first;
    final leadingProduct = report.bestSellers.isEmpty
        ? null
        : report.bestSellers.first;
    return _ReportPanel(
      title: 'Quick insights',
      icon: Icons.lightbulb_outline_rounded,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _ReportInsightLine(
            icon: Icons.trending_up_rounded,
            color: const Color(0xFF15A889),
            title: salesChange == null
                ? 'Sales performance'
                : 'Sales ${salesChange! >= 0 ? 'increased' : 'decreased'} by ${salesChange!.abs().toStringAsFixed(1)}%',
            detail: 'Compared with the previous period.',
          ),
          _ReportInsightLine(
            icon: Icons.groups_2_outlined,
            color: const Color(0xFF2879D0),
            title: 'Leading category',
            detail: bestCategory == null
                ? 'No category sales recorded yet.'
                : '${bestCategory.name} · ${report.total == 0 ? 0 : (bestCategory.amount / report.total * 100).round()}% of sales',
          ),
          _ReportInsightLine(
            icon: Icons.inventory_2_outlined,
            color: const Color(0xFFE58A20),
            title: report.lowStockCount == 0
                ? 'Stock levels look good'
                : 'Stock alert',
            detail: '${report.lowStockCount} products have 1–5 units in stock.',
          ),
          _ReportInsightLine(
            icon: Icons.auto_graph_rounded,
            color: const Color(0xFF8054D9),
            title: 'Top performing product',
            detail: leadingProduct == null
                ? 'No product sales recorded yet.'
                : '${leadingProduct.name} (${leadingProduct.quantity} sold).',
          ),
        ],
      ),
    );
  }
}

class _ReportInsightLine extends StatelessWidget {
  const _ReportInsightLine({
    required this.icon,
    required this.color,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: color.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, color: color, size: 18),
      ),
      const SizedBox(width: 9),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 9,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _ReportCategoryDetails extends StatelessWidget {
  const _ReportCategoryDetails({required this.report, required this.colors});

  final _ReportData report;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) => BouncyCard(
    child: ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      title: const Text(
        'Full category breakdown',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        '${report.categoryCount} categories · exact order value and share',
      ),
      children: report.allCategories.isEmpty
          ? [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('No category sales in this period.'),
              ),
            ]
          : report.allCategories
                .map(
                  (category) => Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            category.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _notificationMoney(category.amount),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 48,
                          child: Text(
                            report.total == 0
                                ? '0%'
                                : '${(category.amount / report.total * 100).toStringAsFixed(1)}%',
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
    ),
  );
}

class _ReportPeriodControls extends StatelessWidget {
  const _ReportPeriodControls({
    required this.label,
    required this.period,
    required this.onPeriodChanged,
    required this.onPrevious,
    required this.onNext,
  });
  final String label;
  final _ReportPeriod period;
  final ValueChanged<_ReportPeriod> onPeriodChanged;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BouncyCard(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 660;
          final periodSelector = SegmentedButton<_ReportPeriod>(
            showSelectedIcon: false,
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              textStyle: const WidgetStatePropertyAll(
                TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
              ),
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? Colors.white
                    : scheme.onSurfaceVariant,
              ),
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? scheme.primary
                    : scheme.surface,
              ),
              side: WidgetStatePropertyAll(
                BorderSide(color: scheme.outlineVariant),
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
              ),
            ),
            segments: const [
              ButtonSegment(
                value: _ReportPeriod.day,
                icon: Icon(Icons.today_outlined, size: 13),
                label: Text('Day'),
              ),
              ButtonSegment(
                value: _ReportPeriod.week,
                icon: Icon(Icons.view_week_outlined, size: 13),
                label: Text('Week'),
              ),
              ButtonSegment(
                value: _ReportPeriod.month,
                icon: Icon(Icons.calendar_view_month_outlined, size: 13),
                label: Text('Month'),
              ),
              ButtonSegment(
                value: _ReportPeriod.year,
                icon: Icon(Icons.event_note_outlined, size: 13),
                label: Text('Year'),
              ),
            ],
            selected: {period},
            onSelectionChanged: (selection) => onPeriodChanged(selection.first),
          );
          final dateNavigation = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ReportNavButton(
                tooltip: 'Previous period',
                icon: Icons.chevron_left_rounded,
                onPressed: onPrevious,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Text(
                    label,
                    key: ValueKey(label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              _ReportNavButton(
                tooltip: 'Next period',
                icon: Icons.chevron_right_rounded,
                onPressed: onNext,
              ),
            ],
          );
          final title = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: amber.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.calendar_month_outlined,
                  color: amber,
                  size: 16,
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 8),
                const Text(
                  'Report period',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ],
            ],
          );
          return Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 8 : 12,
              vertical: compact ? 8 : 6,
            ),
            child: compact
                ? Column(
                    children: [
                      Row(
                        children: [
                          title,
                          const Spacer(),
                          Flexible(child: dateNavigation),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SizedBox(width: double.infinity, child: periodSelector),
                    ],
                  )
                : Row(
                    children: [
                      title,
                      const Spacer(),
                      dateNavigation,
                      const SizedBox(width: 14),
                      periodSelector,
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class _ReportNavButton extends StatelessWidget {
  const _ReportNavButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon, size: 15),
    style: IconButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.primary,
      backgroundColor: Theme.of(
        context,
      ).colorScheme.primary.withValues(alpha: .08),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      fixedSize: const Size(30, 30),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
    ),
  );
}

class _ReportData {
  const _ReportData({
    required this.values,
    required this.labels,
    required this.categories,
    required this.allCategories,
    required this.bestSellers,
    required this.orderCount,
    required this.revenueOrderCount,
    required this.customerCount,
    required this.stockValue,
    required this.lowStockCount,
    required this.paidCount,
    required this.awaitingCount,
    required this.failedCount,
    required this.previousTotal,
    required this.previousOrderCount,
    required this.categoryCount,
  });
  final List<double> values;
  final List<String> labels;
  final List<_CategoryTotal> categories;
  final List<_CategoryTotal> allCategories;
  final List<_ReportBestSeller> bestSellers;
  final int orderCount;
  final int revenueOrderCount;
  final int customerCount;
  final double stockValue;
  final int lowStockCount;
  final int paidCount;
  final int awaitingCount;
  final int failedCount;
  final double previousTotal;
  final int previousOrderCount;
  final int categoryCount;
  double get total => values.fold<double>(0, (sum, value) => sum + value);
  double get averageOrderValue =>
      revenueOrderCount == 0 ? 0 : total / revenueOrderCount;

  factory _ReportData.fromRows(
    List<Map<String, dynamic>> rows,
    _ReportPeriod period,
    DateTime selectedDate,
    List<Map<String, dynamic>> products,
  ) {
    final productById = {
      for (final product in products)
        if (product['id'] != null) product['id'].toString(): product,
    };
    final productCategories = {
      for (final product in products)
        if (product['id'] != null && product['category'] != null)
          product['id'].toString(): product['category'].toString(),
    };
    final start = switch (period) {
      _ReportPeriod.day => DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
      ),
      _ReportPeriod.week => selectedDate.subtract(
        Duration(days: selectedDate.weekday - 1),
      ),
      _ReportPeriod.month => DateTime(selectedDate.year, selectedDate.month),
      _ReportPeriod.year => DateTime(selectedDate.year),
    };
    final end = switch (period) {
      _ReportPeriod.day => start.add(const Duration(days: 1)),
      _ReportPeriod.week => start.add(const Duration(days: 7)),
      _ReportPeriod.month => DateTime(start.year, start.month + 1),
      _ReportPeriod.year => DateTime(start.year + 1),
    };
    final previousStart = switch (period) {
      _ReportPeriod.day => start.subtract(const Duration(days: 1)),
      _ReportPeriod.week => start.subtract(const Duration(days: 7)),
      _ReportPeriod.month => DateTime(start.year, start.month - 1),
      _ReportPeriod.year => DateTime(start.year - 1),
    };
    final labels = switch (period) {
      _ReportPeriod.day => const ['12a', '4a', '8a', '12p', '4p', '8p'],
      _ReportPeriod.week => const [
        'Mon',
        'Tue',
        'Wed',
        'Thu',
        'Fri',
        'Sat',
        'Sun',
      ],
      _ReportPeriod.month => const ['1-7', '8-14', '15-21', '22-28', '29-end'],
      _ReportPeriod.year => const [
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
      ],
    };
    final totals = List<double>.filled(labels.length, 0);
    final categoryTotals = <String, double>{};
    final customerIds = <String>{};
    final bestSellers = <String, _ReportBestSeller>{};
    var paidCount = 0;
    var awaitingCount = 0;
    var failedCount = 0;
    var orderCount = 0;
    var revenueOrderCount = 0;
    var previousTotal = 0.0;
    var previousOrderCount = 0;
    for (final row in rows) {
      final date = DateTime.tryParse(
        (row['created_at'] ?? '').toString(),
      )?.toLocal();
      if (date == null) continue;
      final quantity = _notificationNumber([row['quantity'], row['qty']]) ?? 1;
      final unitPrice = _notificationNumber([row['unit_price']]);
      final amount =
          _notificationNumber([
            row['total_amount'],
            row['total_price'],
            row['amount'],
            row['price'],
          ]) ??
          (unitPrice == null ? 0 : unitPrice * quantity);
      if (!date.isBefore(previousStart) && date.isBefore(start)) {
        if (_isDeliveredOrderRow(row) && amount > 0) {
          previousTotal += amount;
          previousOrderCount++;
        }
        continue;
      }
      if (date.isBefore(start) || !date.isBefore(end)) continue;
      orderCount++;
      final customer =
          [
                row['user_id'],
                row['customer_id'],
                row['customer_email'],
                row['email'],
                row['customer_name'],
              ]
              .map((value) => value?.toString().trim() ?? '')
              .firstWhere(
                (value) => value.isNotEmpty && value.toLowerCase() != 'null',
                orElse: () => '',
              );
      if (customer.isNotEmpty) customerIds.add(customer.toLowerCase());
      final paymentStatus = (row['payment_status'] ?? 'Pending')
          .toString()
          .trim()
          .toLowerCase();
      if (const [
        'paid',
        'completed',
        'successful',
        'success',
        'succeeded',
      ].contains(paymentStatus)) {
        paidCount++;
      } else if (const [
        'failed',
        'expired',
        'cancelled',
        'canceled',
        'refunded',
      ].contains(paymentStatus)) {
        failedCount++;
      } else {
        awaitingCount++;
      }
      if (amount <= 0) continue;
      if (!_isDeliveredOrderRow(row)) continue;
      revenueOrderCount++;
      final bucket = switch (period) {
        _ReportPeriod.day => (date.hour ~/ 4).clamp(0, 5),
        _ReportPeriod.week => date.difference(start).inDays.clamp(0, 6),
        _ReportPeriod.month => ((date.day - 1) ~/ 7).clamp(0, 4),
        _ReportPeriod.year => date.month - 1,
      };
      totals[bucket] += amount;
      final category = _orderCategory(row, productCategories);
      categoryTotals[category] = (categoryTotals[category] ?? 0) + amount;
      final productId = _orderProductId(row);
      final product = productById[productId];
      final productName = _orderProductName(row, product);
      if (productName.isNotEmpty) {
        final key = productId ?? productName.toLowerCase();
        final previous = bestSellers[key];
        bestSellers[key] = _ReportBestSeller(
          name: productName,
          quantity: (previous?.quantity ?? 0) + quantity.toInt(),
          imageUrl:
              previous?.imageUrl ??
              product?['image_url']?.toString() ??
              _reportOrderImage(row),
        );
      }
    }
    final categories =
        categoryTotals.entries
            .map((entry) => _CategoryTotal(entry.key, entry.value))
            .toList()
          ..sort((a, b) => b.amount.compareTo(a.amount));
    final visibleCategories = categories.length <= 4
        ? categories
        : [
            ...categories.take(3),
            _CategoryTotal(
              'Other',
              categories
                  .skip(3)
                  .fold<double>(0, (sum, category) => sum + category.amount),
            ),
          ];
    return _ReportData(
      values: totals,
      labels: labels,
      categories: visibleCategories,
      allCategories: categories,
      bestSellers: bestSellers.values.toList()
        ..sort((a, b) => b.quantity.compareTo(a.quantity)),
      orderCount: orderCount,
      revenueOrderCount: revenueOrderCount,
      customerCount: customerIds.length,
      stockValue: products.fold<double>(
        0,
        (total, product) =>
            total +
            (_notificationNumber([product['price']]) ?? 0) *
                (_notificationNumber([product['stock']]) ?? 0),
      ),
      lowStockCount: products.where((product) {
        final stock = _notificationNumber([product['stock']]) ?? 0;
        return stock >= 0 && stock <= 5;
      }).length,
      paidCount: paidCount,
      awaitingCount: awaitingCount,
      failedCount: failedCount,
      previousTotal: previousTotal,
      previousOrderCount: previousOrderCount,
      categoryCount: categoryTotals.length,
    );
  }
}

bool _isDeliveredOrderRow(Map<String, dynamic> row) =>
    row['status']?.toString().trim().toLowerCase() == 'delivered';

class _ReportBestSeller {
  const _ReportBestSeller({
    required this.name,
    required this.quantity,
    this.imageUrl,
  });

  final String name;
  final int quantity;
  final String? imageUrl;
}

String? _orderProductId(Map<String, dynamic> row) {
  final nested = row['product'] ?? row['item'];
  final value =
      row['product_id'] ??
      row['item_id'] ??
      row['appliance_id'] ??
      row['catalog_product_id'] ??
      row['product_uuid'] ??
      row['productId'] ??
      row['applianceId'] ??
      (nested is Map ? nested['id'] : null);
  return value?.toString();
}

String _orderProductName(
  Map<String, dynamic> row, [
  Map<String, dynamic>? product,
]) {
  final nested = row['product'] ?? row['item'];
  final values = [
    row['product_name'],
    row['product_title'],
    row['model'],
    row['name'],
    row['title'],
    nested is Map ? nested['model'] : nested,
    nested is Map ? nested['name'] : null,
    nested is Map ? nested['title'] : null,
    product?['model'],
    product?['name'],
  ];
  for (final value in values) {
    final name = value?.toString().trim() ?? '';
    if (name.isNotEmpty && name.toLowerCase() != 'null') return name;
  }
  return '';
}

String? _reportOrderImage(Map<String, dynamic> row) {
  final nested = row['product'] ?? row['item'];
  final values = [
    row['image_url'],
    row['image'],
    row['product_image_url'],
    row['product_image'],
    nested is Map ? nested['image_url'] ?? nested['image'] : null,
  ];
  for (final value in values) {
    final image = value?.toString().trim() ?? '';
    if (image.startsWith('http://') || image.startsWith('https://')) {
      return image;
    }
  }
  return null;
}

String _orderCategory(
  Map<String, dynamic> row,
  Map<String, String> productCategories,
) {
  final nestedProduct = row['product'] ?? row['item'];
  final savedCategory =
      row['category'] ??
      row['category_name'] ??
      row['product_category'] ??
      (nestedProduct is Map ? nestedProduct['category'] : null);
  final category = savedCategory?.toString().trim() ?? '';
  if (category.isNotEmpty) return category;

  final productId =
      row['product_id'] ??
      row['item_id'] ??
      row['appliance_id'] ??
      row['catalog_product_id'] ??
      row['product_uuid'] ??
      row['productId'] ??
      row['applianceId'] ??
      (nestedProduct is Map ? nestedProduct['id'] : null);
  return productCategories[productId?.toString()] ?? 'Uncategorized';
}

class _CategoryTotal {
  const _CategoryTotal(this.name, this.amount);
  final String name;
  final double amount;
}

class _ReportsMessage extends StatelessWidget {
  const _ReportsMessage(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Text(message, textAlign: TextAlign.center),
  );
}

class _RevenueChartPainter extends CustomPainter {
  const _RevenueChartPainter({
    required this.data,
    required this.labels,
    required this.primaryColor,
    required this.textColor,
    required this.formatValue,
  });
  final List<double> data;
  final List<String> labels;
  final Color primaryColor;
  final Color textColor;
  final String Function(double) formatValue;
  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty || labels.isEmpty) return;
    final maxValue = data.reduce((a, b) => a > b ? a : b);
    final max = maxValue > 0 ? maxValue : 1.0;
    final chart = Rect.fromLTWH(62, 10, size.width - 72, size.height - 38);
    final grid = Paint()
      ..color = textColor.withValues(alpha: .12)
      ..strokeWidth = 1;
    final line = Paint()
      ..color = primaryColor
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final points = List.generate(
      data.length,
      (i) => Offset(
        chart.left + chart.width * i / (data.length - 1),
        chart.bottom - data[i] / max * chart.height,
      ),
    );
    for (var i = 0; i < 4; i++) {
      final y = chart.top + chart.height * i / 3;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), grid);
      _drawText(
        canvas,
        formatValue(max * (3 - i) / 3),
        Offset(chart.left - 8, y - 7),
        alignRight: true,
      );
    }
    final fill = Path()
      ..moveTo(points.first.dx, chart.bottom)
      ..lineTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      fill.lineTo(point.dx, point.dy);
    }
    fill.lineTo(points.last.dx, chart.bottom);
    fill.close();
    canvas.drawPath(fill, Paint()..color = primaryColor.withValues(alpha: .08));
    final trend = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      trend.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(trend, line);
    for (var i = 0; i < points.length; i++) {
      canvas.drawCircle(points[i], 5, Paint()..color = amber);
      canvas.drawCircle(points[i], 2, Paint()..color = Colors.white);
      _drawText(canvas, labels[i], Offset(points[i].dx, chart.bottom + 9));
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset, {
    bool alignRight = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: textColor, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(
        alignRight ? offset.dx - painter.width : offset.dx - painter.width / 2,
        offset.dy,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _RevenueChartPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.labels != labels ||
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.textColor != textColor;
}

class _CategoryChartPainter extends CustomPainter {
  const _CategoryChartPainter({
    required this.background,
    required this.categories,
    required this.primaryColor,
  });
  final Color background;
  final List<_CategoryTotal> categories;
  final Color primaryColor;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2 - 8;
    final total = categories.fold<double>(
      0,
      (sum, category) => sum + category.amount,
    );
    final colors = [
      primaryColor,
      amber,
      const Color(0xFF2D8A68),
      const Color(0xFFB8C3D1),
    ];
    var start = -1.5708;
    for (var i = 0; i < categories.length; i++) {
      final sweep = total == 0 ? 0.0 : 6.2832 * categories[i].amount / total;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep - .025,
        true,
        Paint()..color = colors[i % colors.length],
      );
      start += sweep;
    }
    if (categories.isEmpty) {
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = Colors.grey.withValues(alpha: .18),
      );
    }
    canvas.drawCircle(center, radius * .58, Paint()..color = background);
  }

  @override
  bool shouldRepaint(covariant _CategoryChartPainter oldDelegate) =>
      oldDelegate.background != background ||
      oldDelegate.categories != categories;
}

class _CategoryLegend extends StatelessWidget {
  const _CategoryLegend({required this.categories, required this.primaryColor});
  final List<_CategoryTotal> categories;
  final Color primaryColor;
  @override
  Widget build(BuildContext context) {
    final total = categories.fold<double>(
      0,
      (sum, category) => sum + category.amount,
    );
    final colors = [
      primaryColor,
      amber,
      const Color(0xFF2D8A68),
      const Color(0xFFB8C3D1),
    ];
    if (categories.isEmpty) {
      return Center(
        child: Text(
          'No category sales in this period',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: categories.length,
      physics: const ClampingScrollPhysics(),
      separatorBuilder: (context, index) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        final category = categories[index];
        final share = total == 0 ? 0 : (category.amount / total * 100).round();
        return _LegendRow(
          category.name,
          '${_notificationMoney(category.amount)} · $share%',
          colors[index % colors.length],
        );
      },
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow(this.name, this.value, this.color);
  final String name, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class NotificationReadStore {
  const NotificationReadStore({this.client, this.userId});

  final SupabaseClient? client;
  final String? userId;

  String get _storageKey =>
      'admin_notification_read_order_ids_${userId ?? 'local'}';
  String get _legacyMigrationKey =>
      'admin_notification_legacy_reads_migrated_${userId ?? 'local'}';
  String get _initialOrderBaselineKey =>
      'admin_notification_initial_order_baseline_v1_${userId ?? 'local'}';

  Future<bool> needsInitialOrderBaseline() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_initialOrderBaselineKey) != true;
  }

  Future<void> completeInitialOrderBaseline(Set<String> orderIds) async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(_initialOrderBaselineKey) == true) return;
    final savedIds = (preferences.getStringList(_storageKey) ?? []).toSet();
    await save({...savedIds, ...orderIds});
    await preferences.setBool(_initialOrderBaselineKey, true);
  }

  Future<bool> needsLegacyReadMigration() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_legacyMigrationKey) != true;
  }

  Future<void> completeLegacyReadMigration() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_legacyMigrationKey, true);
  }

  Future<Set<String>> load() async {
    final preferences = await SharedPreferences.getInstance();
    final localIds = (preferences.getStringList(_storageKey) ?? []).toSet();
    final backend = client;
    final currentUserId = userId;
    if (backend == null || currentUserId == null) return localIds;

    try {
      final rows = await backend
          .from('notification_reads')
          .select('order_id')
          .eq('user_id', currentUserId);
      final savedIds = rows
          .map((row) => row['order_id']?.toString())
          .whereType<String>()
          .toSet();
      final allIds = {...localIds, ...savedIds};
      await preferences.setStringList(_storageKey, allIds.toList());
      unawaited(_syncRemote(allIds));
      return allIds;
    } catch (_) {
      return localIds;
    }
  }

  Future<void> save(Set<String> orderIds) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(_storageKey, orderIds.toList());
    await _syncRemote(orderIds);
  }

  Future<void> _syncRemote(Set<String> orderIds) async {
    final backend = client;
    final currentUserId = userId;
    if (backend == null || currentUserId == null || orderIds.isEmpty) return;
    try {
      await backend
          .from('notification_reads')
          .upsert(
            orderIds
                .map(
                  (orderId) => {'user_id': currentUserId, 'order_id': orderId},
                )
                .toList(),
            onConflict: 'user_id,order_id',
          );
    } catch (_) {
      // Local preferences remain available until the remote table is reachable.
    }
  }
}

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({
    super.key,
    this.authClient,
    this.onReadStateChanged,
  });
  final SupabaseClient? authClient;
  final VoidCallback? onReadStateChanged;
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final Set<String> readOrderIds = {};
  final Map<String, Future<Map<String, dynamic>?>> _productCache = {};
  late final NotificationReadStore _readStore;
  bool _readStateLoaded = false;
  bool _legacyReadMigrationPending = false;
  bool _legacyReadMigrationScheduled = false;
  bool _initialOrderBaselinePending = false;
  bool _initialOrderBaselineScheduled = false;

  @override
  void initState() {
    super.initState();
    _readStore = NotificationReadStore(
      client: widget.authClient,
      userId: widget.authClient?.auth.currentUser?.id,
    );
    _restoreReadOrderIds();
  }

  Future<void> _restoreReadOrderIds() async {
    try {
      final savedIds = await _readStore.load();
      final needsMigration = await _readStore.needsLegacyReadMigration();
      final needsBaseline = await _readStore.needsInitialOrderBaseline();
      if (!mounted) return;
      setState(() {
        readOrderIds.addAll(savedIds);
        _legacyReadMigrationPending = needsMigration;
        _initialOrderBaselinePending = needsBaseline;
        _readStateLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _readStateLoaded = true);
    }
  }

  Future<void> _saveReadOrderIds() async {
    try {
      await _readStore.save(readOrderIds);
    } catch (_) {
      // Keep the current session usable if local persistence is unavailable.
    }
  }

  Future<void> _markRead(String orderId) async {
    if (!readOrderIds.add(orderId)) return;
    setState(() {});
    await _saveReadOrderIds();
    widget.onReadStateChanged?.call();
  }

  Future<void> _markAllRead(List<Map<String, dynamic>> orders) async {
    readOrderIds.addAll(orders.map((order) => order['id'].toString()));
    setState(() {});
    await _saveReadOrderIds();
    widget.onReadStateChanged?.call();
  }

  Future<void> _markExistingNotificationsRead(
    List<Map<String, dynamic>> orders,
  ) async {
    final orderIds = orders.map((order) => order['id'].toString()).toSet();
    readOrderIds.addAll(orderIds);
    setState(() {
      _legacyReadMigrationPending = false;
      _initialOrderBaselinePending = false;
    });
    await _saveReadOrderIds();
    await _readStore.completeLegacyReadMigration();
    await _readStore.completeInitialOrderBaseline(orderIds);
    widget.onReadStateChanged?.call();
  }

  Future<void> _markInitialOrdersRead(List<Map<String, dynamic>> orders) async {
    final orderIds = orders.map((order) => order['id'].toString()).toSet();
    try {
      await _readStore.completeInitialOrderBaseline(orderIds);
      if (!mounted) return;
      setState(() {
        readOrderIds.addAll(orderIds);
        _initialOrderBaselinePending = false;
      });
      widget.onReadStateChanged?.call();
    } catch (error) {
      debugPrint(
        'Unable to establish initial order notification baseline: $error',
      );
      if (mounted) setState(() => _initialOrderBaselineScheduled = false);
    }
  }

  Future<Map<String, dynamic>?> _loadProduct(Map<String, dynamic> order) {
    final nestedProduct = order['product'] ?? order['item'];
    if (nestedProduct is Map) {
      return Future.value(Map<String, dynamic>.from(nestedProduct));
    }
    final productId =
        order['product_id'] ??
        order['item_id'] ??
        order['appliance_id'] ??
        order['catalog_product_id'] ??
        order['product_uuid'] ??
        order['productId'] ??
        order['applianceId'];
    final client = widget.authClient;
    if (client == null || productId == null) return Future.value(null);
    return _productCache.putIfAbsent(productId.toString(), () async {
      try {
        return await client
            .from('products')
            .select()
            .eq('id', productId)
            .maybeSingle();
      } catch (_) {
        return null;
      }
    });
  }

  void _showOrderDetails(Map<String, dynamic> order) {
    final productFuture = _loadProduct(order);
    showDialog<void>(
      context: context,
      builder: (context) => FutureBuilder<Map<String, dynamic>?>(
        future: productFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AlertDialog(
              content: SizedBox(
                height: 100,
                child: Center(child: CircularProgressIndicator()),
              ),
            );
          }
          return _NotificationOrderDetails(
            order: order,
            product: snapshot.data,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.authClient;
    if (client == null) {
      return PageFrame(
        title: 'Notifications',
        subtitle: 'Stay current with what needs your attention.',
        child: const _NotificationsMessage(
          'Order notifications will appear here when connected to your store.',
        ),
      );
    }
    final stream = client
        .from('orders')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false);
    return PageFrame(
      title: 'Notifications',
      subtitle: 'Stay current with what needs your attention.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BannerManager(client: client),
          const SizedBox(height: 18),
          Align(
            alignment: Alignment.centerRight,
            child: AnnouncementCreateButton(authClient: client),
          ),
          const SizedBox(height: 18),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: stream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const _NotificationsMessage(
                  'Unable to load order notifications. Check the orders table and realtime settings.',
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
              if (!_readStateLoaded) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(40),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              final orders = snapshot.data!;
              if (_legacyReadMigrationPending) {
                if (!_legacyReadMigrationScheduled) {
                  _legacyReadMigrationScheduled = true;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _markExistingNotificationsRead(orders);
                  });
                }
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(40),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (_initialOrderBaselinePending) {
                if (!_initialOrderBaselineScheduled) {
                  _initialOrderBaselineScheduled = true;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _markInitialOrdersRead(orders);
                  });
                }
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(40),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              final unreadOrders = orders
                  .where(
                    (order) => !readOrderIds.contains(order['id'].toString()),
                  )
                  .toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: 4,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          children: [
                            Text(
                              'Recent activity',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.primary.withValues(alpha: .09),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '${unreadOrders.length} unread ${unreadOrders.length == 1 ? 'order' : 'orders'}',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        TextButton.icon(
                          onPressed: unreadOrders.isEmpty
                              ? null
                              : () => _markAllRead(unreadOrders),
                          icon: const Icon(Icons.done_all_rounded, size: 17),
                          label: const Text('Mark all read'),
                        ),
                      ],
                    ),
                  ),
                  if (unreadOrders.isEmpty)
                    const _NotificationsMessage(
                      "You're all caught up. No unread order notifications.",
                    )
                  else
                    Column(
                      children: unreadOrders.map((order) {
                        final id = order['id'].toString();
                        final customer = (order['customer_name'] ?? 'Customer')
                            .toString();
                        final model = _notificationModel(order);
                        final productFuture = model.isEmpty
                            ? _loadProduct(order)
                            : null;
                        final quantity = _notificationNumber([
                          order['quantity'],
                          order['qty'],
                        ]);
                        final total = _notificationNumber([
                          order['total_amount'],
                          order['total_price'],
                          order['amount'],
                          order['price'],
                        ]);
                        final isRead = readOrderIds.contains(id);
                        return FutureBuilder<Map<String, dynamic>?>(
                          future: productFuture,
                          builder: (context, snapshot) {
                            final resolvedModel = model.isNotEmpty
                                ? model
                                : _notificationModel(order, snapshot.data);
                            final title = resolvedModel.isNotEmpty
                                ? '$customer ordered $resolvedModel'
                                : 'New order placed by $customer';
                            final unitPrice = _notificationNumber([
                              order['unit_price'],
                              snapshot.data?['price'],
                            ]);
                            final priceLabel = total != null
                                ? 'Total: ${_notificationMoney(total)}'
                                : 'Price: ${_notificationMoney(unitPrice)}';
                            return _OrderNotificationCard(
                              title: title,
                              quantity: quantity?.toInt(),
                              priceLabel: priceLabel,
                              createdAt: DateTime.tryParse(
                                (order['created_at'] ?? '').toString(),
                              )?.toLocal(),
                              isRead: isRead,
                              onTap: () async {
                                await _markRead(id);
                                if (!mounted) return;
                                _showOrderDetails(order);
                              },
                            );
                          },
                        );
                      }).toList(),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _OrderNotificationCard extends StatelessWidget {
  const _OrderNotificationCard({
    required this.title,
    required this.quantity,
    required this.priceLabel,
    required this.createdAt,
    required this.isRead,
    required this.onTap,
  });

  final String title;
  final int? quantity;
  final String priceLabel;
  final DateTime? createdAt;
  final bool isRead;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = colors.primary;
    return BouncyCard(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: isRead ? 0 : 1,
      color: isRead ? colors.surface : Color.lerp(colors.surface, accent, .045),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isRead
              ? colors.outlineVariant.withValues(alpha: .72)
              : accent.withValues(alpha: .24),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color.lerp(accent, Colors.white, .16)!, accent],
                  ),
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: .2),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.shopping_bag_outlined,
                  color: Colors.white,
                  size: 21,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          'NEW ORDER',
                          style: TextStyle(
                            color: accent,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .9,
                          ),
                        ),
                        if (!isRead)
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: colors.tertiary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        if (createdAt != null)
                          Text(
                            _notificationTimeAgo(createdAt!),
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: isRead ? FontWeight.w600 : FontWeight.w800,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 5,
                      children: [
                        _NotificationDetail(
                          icon: Icons.inventory_2_outlined,
                          label:
                              '${quantity ?? '—'} ${quantity == 1 ? 'item' : 'items'}',
                        ),
                        _NotificationDetail(
                          icon: Icons.payments_outlined,
                          label: priceLabel,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.arrow_forward_ios_rounded, size: 15, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationDetail extends StatelessWidget {
  const _NotificationDetail({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 14,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

String _notificationTimeAgo(DateTime createdAt) {
  final elapsed = DateTime.now().difference(createdAt);
  if (elapsed.isNegative || elapsed.inSeconds < 60) return 'Just now';
  if (elapsed.inMinutes < 60) return '${elapsed.inMinutes}m ago';
  if (elapsed.inHours < 24) return '${elapsed.inHours}h ago';
  if (elapsed.inDays < 7) return '${elapsed.inDays}d ago';
  return '${createdAt.month}/${createdAt.day}/${createdAt.year}';
}

class _NotificationOrderDetails extends StatelessWidget {
  const _NotificationOrderDetails({required this.order, this.product});

  final Map<String, dynamic> order;
  final Map<String, dynamic>? product;

  @override
  Widget build(BuildContext context) {
    final orderId = (order['order_id'] ?? order['id'] ?? '—').toString();
    final model = _notificationText([
      order['model'],
      order['product_model'],
      order['model_name'],
      order['product_name'],
      order['item_name'],
      order['appliance_model'],
      if (order['product'] is! Map) order['product'],
      if (order['item'] is! Map) order['item'],
      if (order['appliance'] is! Map) order['appliance'],
      product?['model'],
    ], fallback: 'Appliance model unavailable');
    final image = _notificationText([
      order['image_url'],
      order['image'],
      product?['image_url'],
    ], fallback: '');
    final quantity =
        _notificationNumber([order['quantity'], order['qty']])?.toInt() ?? 1;
    final unitPrice = _notificationNumber([
      order['unit_price'],
      product?['price'],
    ]);
    final total =
        _notificationNumber([
          order['total_amount'],
          order['total_price'],
          order['amount'],
          order['price'],
        ]) ??
        (unitPrice == null ? null : unitPrice * quantity);
    final status = _notificationText([order['status']], fallback: 'Pending');
    final payment = _notificationText([
      order['payment_status'],
    ], fallback: 'Pending');
    final createdAt = DateTime.tryParse(
      (order['created_at'] ?? '').toString(),
    )?.toLocal();

    final colors = Theme.of(context).colorScheme;
    final customer = (order['customer_name'] ?? 'Customer').toString();
    final maxHeight = MediaQuery.sizeOf(context).height * .86;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 20, 16),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: colors.primary.withValues(alpha: .1),
                    foregroundColor: colors.primary,
                    child: const Icon(Icons.receipt_long_outlined),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Order details',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 3),
                        Tooltip(
                          message: 'Order #$orderId',
                          child: Text(
                            'Order #$orderId',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 104,
                              height: 104,
                              child: image.isEmpty
                                  ? const _NotificationImagePlaceholder()
                                  : Image.network(
                                      image,
                                      fit: BoxFit.contain,
                                      errorBuilder: (context, error, stackTrace) =>
                                          const _NotificationImagePlaceholder(),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  model,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 12),
                                _NotificationMetaLine(
                                  icon: Icons.person_outline,
                                  text: customer,
                                ),
                                const SizedBox(height: 6),
                                _NotificationMetaLine(
                                  icon: Icons.shopping_bag_outlined,
                                  text:
                                      '$quantity ${quantity == 1 ? 'item' : 'items'}',
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _NotificationStateBadge(
                          label: 'Order',
                          value: status,
                          color: _notificationStateColor(status, context),
                        ),
                        _NotificationStateBadge(
                          label: 'Payment',
                          value: payment,
                          color: _notificationStateColor(payment, context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: .07),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'TOTAL AMOUNT',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: colors.onSurfaceVariant,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: .7,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _notificationMoney(total),
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(
                                        color: colors.primary,
                                        fontWeight: FontWeight.w800,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          if (unitPrice != null)
                            Text(
                              '${_notificationMoney(unitPrice)} each',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: colors.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                    if (createdAt != null) ...[
                      const SizedBox(height: 18),
                      _NotificationMetaLine(
                        icon: Icons.schedule_outlined,
                        text:
                            '${MaterialLocalizations.of(context).formatMediumDate(createdAt)} · '
                            '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(createdAt))}',
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 18),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationMetaLine extends StatelessWidget {
  const _NotificationMetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(
        icon,
        size: 17,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      const SizedBox(width: 7),
      Expanded(
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    ],
  );
}

class _NotificationStateBadge extends StatelessWidget {
  const _NotificationStateBadge({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 8, color: color),
        const SizedBox(width: 7),
        Text(
          '$label · $value',
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

Color _notificationStateColor(String value, BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  final state = value.toLowerCase();
  if (state.contains('pending') ||
      state.contains('process') ||
      state.contains('unpaid')) {
    return Colors.orange.shade800;
  }
  if (state.contains('paid') ||
      state.contains('complete') ||
      state.contains('deliver') ||
      state.contains('success')) {
    return Colors.green.shade700;
  }
  if (state.contains('cancel') ||
      state.contains('fail') ||
      state.contains('refund') ||
      state.contains('reject')) {
    return colors.error;
  }
  return colors.primary;
}

class _NotificationImagePlaceholder extends StatelessWidget {
  const _NotificationImagePlaceholder();

  @override
  Widget build(BuildContext context) => Container(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Center(
      child: Icon(
        Icons.image_outlined,
        size: 42,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

String _notificationText(List<dynamic> values, {required String fallback}) {
  for (final value in values) {
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString();
    }
  }
  return fallback;
}

String _notificationModel(
  Map<String, dynamic> order, [
  Map<String, dynamic>? product,
]) {
  final nestedProduct = order['product'];
  final nestedItem = order['item'];
  return _notificationText([
    order['model'],
    order['product_model'],
    order['model_name'],
    order['product_name'],
    order['item_name'],
    order['appliance_model'],
    if (nestedProduct is! Map) nestedProduct,
    if (nestedItem is! Map) nestedItem,
    if (order['appliance'] is! Map) order['appliance'],
    product?['model'],
    if (nestedProduct is Map) nestedProduct['model'],
    if (nestedItem is Map) nestedItem['model'],
  ], fallback: '');
}

double? _notificationNumber(List<dynamic> values) {
  for (final value in values) {
    if (value is num) return value.toDouble();
    if (value != null) {
      final parsed = double.tryParse(value.toString());
      if (parsed != null) return parsed;
    }
  }
  return null;
}

String _notificationMoney(double? amount) =>
    amount == null ? '—' : '₱${amount.toStringAsFixed(2)}';

class _NotificationsMessage extends StatelessWidget {
  const _NotificationsMessage(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => BouncyCard(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Center(child: Text(message, textAlign: TextAlign.center)),
    ),
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.displayName,
    required this.dark,
    required this.onThemeChanged,
    required this.palette,
    required this.onPaletteChanged,
    required this.onLogout,
  });
  final String displayName;
  final bool dark;
  final ValueChanged<bool> onThemeChanged;
  final AppThemePalette palette;
  final ValueChanged<AppThemePalette> onPaletteChanged;
  final VoidCallback onLogout;
  @override
  Widget build(BuildContext context) {
    final paletteColor = palette.color;
    final colors = Theme.of(context).colorScheme;
    return PageFrame(
      title: 'Settings',
      subtitle: 'Manage your account and workspace preferences.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  paletteColor,
                  Color.lerp(paletteColor, Colors.black, .2)!,
                ],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: colors.secondary,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Center(
                    child: Text(
                      displayName.isEmpty ? '?' : displayName[0].toUpperCase(),
                      style: TextStyle(
                        color: colors.onSecondary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Administrator account',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .72),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.verified_user_outlined,
                  color: colors.onPrimary.withValues(alpha: .85),
                  size: 21,
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          Text(
            'APPEARANCE',
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          MetallicPanel(
            watermark: Icons.tune_rounded,
            borderRadius: 14,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        dark
                            ? Icons.dark_mode_outlined
                            : Icons.light_mode_outlined,
                        color: paletteColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Display brightness',
                            style: TextStyle(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            dark ? 'Dark appearance' : 'Light appearance',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _AppearanceModeOption(
                        title: 'Light',
                        subtitle: 'Bright & clear',
                        icon: Icons.light_mode_rounded,
                        selected: !dark,
                        onTap: () => onThemeChanged(false),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _AppearanceModeOption(
                        title: 'Night',
                        subtitle: 'Easy on the eyes',
                        icon: Icons.nightlight_round,
                        selected: dark,
                        onTap: () => onThemeChanged(true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const Divider(height: 1),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'System color',
                        style: TextStyle(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      palette.label,
                      style: TextStyle(
                        color: paletteColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Choose a palette used across cards, navigation, icons, and controls.',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 12,
                  children: [
                    for (final option in AppThemePalette.values)
                      _PaletteSwatch(
                        palette: option,
                        selected: option == palette,
                        onTap: () => onPaletteChanged(option),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          MetallicPanel(
            watermark: Icons.logout_rounded,
            borderRadius: 16,
            padding: const EdgeInsets.all(18),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 430;
                final message = Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: colors.error.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        Icons.logout_rounded,
                        color: colors.error,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ready to sign out?',
                            style: TextStyle(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'You can sign back in anytime.',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
                final button = FilledButton.icon(
                  onPressed: onLogout,
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Sign out'),
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: colors.onError,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                );
                if (compact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [message, const SizedBox(height: 14), button],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: message),
                    const SizedBox(width: 18),
                    button,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AppearanceModeOption extends StatelessWidget {
  const _AppearanceModeOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title appearance',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: selected
                  ? colors.primary.withValues(alpha: .18)
                  : colors.surface.withValues(alpha: .62),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? colors.primary.withValues(alpha: .82)
                    : colors.outlineVariant,
                width: selected ? 1.5 : 1,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: colors.primary.withValues(alpha: .16),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : const [],
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: selected
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color.lerp(colors.primary, Colors.white, .12)!,
                              colors.primary,
                            ],
                          )
                        : null,
                    color: selected ? null : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    color: selected
                        ? colors.onPrimary
                        : colors.onSurfaceVariant,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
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
                if (selected) ...[
                  const SizedBox(width: 5),
                  Icon(
                    Icons.check_circle_rounded,
                    color: colors.primary,
                    size: 18,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final AppThemePalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 66,
    child: Tooltip(
      message: '${palette.label} system color',
      child: Semantics(
        button: true,
        selected: selected,
        label: '${palette.label} system color',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 44,
                  height: 44,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? palette.color : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.color,
                      shape: BoxShape.circle,
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 20,
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  palette.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected
                        ? const Color(0xFF18324A)
                        : const Color(0xFF718497),
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
