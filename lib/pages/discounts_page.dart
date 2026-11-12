import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/bouncy_card.dart';

enum _DiscountKind { percentage, fixed }

class _DiscountProduct {
  const _DiscountProduct({
    required this.id,
    required this.name,
    required this.model,
    required this.category,
    required this.price,
    required this.stock,
    required this.icon,
    required this.imageUrl,
  });

  final String id;
  final String name;
  final String model;
  final String category;
  final double price;
  final int stock;
  final IconData icon;
  final String? imageUrl;

  factory _DiscountProduct.fromMap(Map<String, dynamic> row) {
    final category = row['category']?.toString().trim();
    final model = (row['model'] ?? row['name'] ?? 'Unnamed product')
        .toString()
        .trim();
    return _DiscountProduct(
      id: row['id'].toString(),
      name: model.isEmpty ? 'Unnamed product' : model,
      model: (row['model_number'] ?? row['sku'] ?? '').toString(),
      category: category == null || category.isEmpty
          ? 'Uncategorized'
          : category,
      price: (row['price'] as num?)?.toDouble() ?? 0,
      stock: (row['stock'] as num?)?.toInt() ?? 0,
      icon: _iconForCategory(category ?? ''),
      imageUrl: row['image_url']?.toString(),
    );
  }

  static IconData _iconForCategory(String category) {
    final value = category.toLowerCase();
    if (value.contains('television') || value.contains('entertainment')) {
      return Icons.tv_rounded;
    }
    if (value.contains('laundry') || value.contains('washing')) {
      return Icons.local_laundry_service_outlined;
    }
    if (value.contains('refrigeration') || value.contains('refrigerator')) {
      return Icons.kitchen_outlined;
    }
    if (value.contains('air conditioning')) return Icons.ac_unit_rounded;
    if (value.contains('kitchen') || value.contains('cooking')) {
      return Icons.soup_kitchen_outlined;
    }
    if (value.contains('audio')) return Icons.speaker_outlined;
    return Icons.devices_other_outlined;
  }
}

class _ProductDiscount {
  const _ProductDiscount({
    required this.product,
    required this.kind,
    required this.value,
    required this.startDate,
    required this.endDate,
    required this.enabled,
    this.hasDiscount = true,
  });

  final _DiscountProduct product;
  final _DiscountKind kind;
  final double value;
  final DateTime startDate;
  final DateTime endDate;
  final bool enabled;
  final bool hasDiscount;

  factory _ProductDiscount.fromMap(
    _DiscountProduct product,
    Map<String, dynamic> row,
  ) => _ProductDiscount(
    product: product,
    kind: row['discount_type'] == 'fixed'
        ? _DiscountKind.fixed
        : _DiscountKind.percentage,
    value: (row['discount_value'] as num).toDouble(),
    startDate: DateTime.parse(row['starts_at'].toString()),
    endDate: DateTime.parse(row['ends_at'].toString()),
    enabled: row['is_active'] as bool? ?? false,
  );

  double get savings => !hasDiscount
      ? 0
      : kind == _DiscountKind.percentage
      ? product.price * value / 100
      : value;

  double get salePrice => (product.price - savings).clamp(0, product.price);

  String get status {
    if (!hasDiscount) return 'No discount';
    if (!enabled) return 'Paused';
    final today = DateUtils.dateOnly(DateTime.now());
    if (today.isBefore(DateUtils.dateOnly(startDate))) return 'Scheduled';
    if (today.isAfter(DateUtils.dateOnly(endDate))) return 'Expired';
    return 'Active';
  }

  _ProductDiscount copyWith({
    _DiscountProduct? product,
    _DiscountKind? kind,
    double? value,
    DateTime? startDate,
    DateTime? endDate,
    bool? enabled,
    bool? hasDiscount,
  }) => _ProductDiscount(
    product: product ?? this.product,
    kind: kind ?? this.kind,
    value: value ?? this.value,
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
    enabled: enabled ?? this.enabled,
    hasDiscount: hasDiscount ?? this.hasDiscount,
  );

  factory _ProductDiscount.empty(_DiscountProduct product) => _ProductDiscount(
    product: product,
    kind: _DiscountKind.percentage,
    value: 0,
    startDate: DateUtils.dateOnly(DateTime.now()),
    endDate: DateUtils.dateOnly(DateTime.now()),
    enabled: false,
    hasDiscount: false,
  );
}

class DiscountsPage extends StatefulWidget {
  const DiscountsPage({super.key, this.authClient});

  final SupabaseClient? authClient;

  @override
  State<DiscountsPage> createState() => _DiscountsPageState();
}

class _DiscountsPageState extends State<DiscountsPage> {
  final _products = <_DiscountProduct>[];

  final _searchController = TextEditingController();
  final _valueController = TextEditingController();
  final _discounts = <_ProductDiscount>[];
  bool _loadingProducts = true;
  String? _productLoadError;
  bool _saving = false;

  String _categoryFilter = 'All categories';
  String _statusFilter = 'All discounts';
  _DiscountProduct? _selectedProduct;
  _DiscountKind _selectedKind = _DiscountKind.percentage;
  DateTime _startDate = DateUtils.dateOnly(DateTime.now());
  DateTime _endDate = DateUtils.dateOnly(
    DateTime.now(),
  ).add(const Duration(days: 30));
  bool _enabled = true;
  bool _editing = false;
  bool _formDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _valueController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    final client = widget.authClient;
    if (client == null) {
      if (mounted) {
        setState(() {
          _loadingProducts = false;
          _productLoadError = 'Connect your database to load catalog products.';
        });
      }
      return;
    }

    setState(() {
      _loadingProducts = true;
      _productLoadError = null;
    });
    try {
      final rows = await client
          .from('products')
          .select('id, model, category, price, stock, image_url')
          .order('created_at', ascending: false);
      final products = rows
          .map((row) => _DiscountProduct.fromMap(row))
          .toList();
      final discountRows = await client
          .from('product_discounts')
          .select(
            'product_id, discount_type, discount_value, starts_at, ends_at, is_active',
          );
      if (!mounted) return;

      final savedDiscounts = {
        for (final row in discountRows) row['product_id'].toString(): row,
      };
      setState(() {
        _products
          ..clear()
          ..addAll(products);
        _discounts
          ..clear()
          ..addAll(
            products.map(
              (product) => savedDiscounts[product.id] == null
                  ? _ProductDiscount.empty(product)
                  : _ProductDiscount.fromMap(
                      product,
                      savedDiscounts[product.id]!,
                    ),
            ),
          );
        if (!_products.any((product) => product.category == _categoryFilter)) {
          _categoryFilter = 'All categories';
        }
        final selectedProductId = _selectedProduct?.id;
        _selectedProduct = null;
        if (selectedProductId != null) {
          for (final product in _products) {
            if (product.id == selectedProductId) {
              _selectedProduct = product;
              break;
            }
          }
        }
        _loadingProducts = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingProducts = false;
        _productLoadError =
            'Unable to load catalog products and saved discounts: $error';
      });
    }
  }

  List<_ProductDiscount> get _visibleDiscounts {
    final query = _searchController.text.trim().toLowerCase();
    return _discounts.where((discount) {
      final product = discount.product;
      final matchesQuery =
          query.isEmpty ||
          product.name.toLowerCase().contains(query) ||
          product.model.toLowerCase().contains(query);
      final matchesCategory =
          _categoryFilter == 'All categories' ||
          product.category == _categoryFilter;
      final matchesStatus =
          _statusFilter == 'All discounts' ||
          (_statusFilter == 'No discount' && !discount.hasDiscount) ||
          discount.status == _statusFilter;
      return matchesQuery && matchesCategory && matchesStatus;
    }).toList();
  }

  int _countStatus(String status) =>
      _discounts.where((discount) => discount.status == status).length;

  void _beginAdd({bool openDialog = false}) {
    if (_products.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('There are no catalog products yet.')),
        );
      return;
    }
    setState(() {
      _selectedProduct = null;
      _selectedKind = _DiscountKind.percentage;
      _valueController.clear();
      _startDate = DateUtils.dateOnly(DateTime.now());
      _endDate = DateUtils.dateOnly(
        DateTime.now(),
      ).add(const Duration(days: 30));
      _enabled = true;
      _editing = false;
    });
    if (openDialog) _showFormDialog();
  }

  void _beginEdit(_ProductDiscount discount, {required bool openDialog}) {
    setState(() {
      _selectedProduct = discount.product;
      _selectedKind = discount.kind;
      _valueController.text = _numberText(discount.value);
      _startDate = discount.startDate;
      _endDate = discount.endDate;
      _enabled = discount.enabled;
      _editing = true;
    });
    if (openDialog) _showFormDialog();
  }

  void _updateForm(VoidCallback update, StateSetter? dialogSetState) {
    if (mounted) setState(update);
    dialogSetState?.call(() {});
  }

  Future<void> _saveDiscount({StateSetter? dialogSetState}) async {
    final product = _selectedProduct;
    final value = double.tryParse(_valueController.text.trim());
    if (product == null || value == null || !value.isFinite || value <= 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Choose a product and enter a discount value.'),
          ),
        );
      return;
    }
    if (_selectedKind == _DiscountKind.percentage && value > 100) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Percentage must be 100 or less.')),
        );
      return;
    }
    if (value >= product.price && _selectedKind == _DiscountKind.fixed) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Fixed discount must be less than the product price.',
            ),
          ),
        );
      return;
    }
    if (_endDate.isBefore(_startDate)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('End date must be after start date.')),
        );
      return;
    }

    final updated = _ProductDiscount(
      product: product,
      kind: _selectedKind,
      value: value,
      startDate: _startDate,
      endDate: _endDate,
      enabled: _enabled,
    );
    final wasEditing = _editing;
    final client = widget.authClient;
    if (client == null) {
      _showError('Connect to the database before saving discounts.');
      return;
    }
    _updateForm(() => _saving = true, dialogSetState);
    try {
      await client.from('product_discounts').upsert({
        'product_id': product.id,
        'discount_type': _selectedKind == _DiscountKind.percentage
            ? 'percentage'
            : 'fixed',
        'discount_value': value,
        'starts_at': _dateForDatabase(_startDate),
        'ends_at': _dateForDatabase(_endDate),
        'is_active': _enabled,
      }, onConflict: 'product_id');
      if (!mounted) return;
      setState(() {
        final existingIndex = _discounts.indexWhere(
          (discount) => discount.product.id == product.id,
        );
        if (existingIndex == -1) {
          _discounts.add(updated);
        } else {
          _discounts[existingIndex] = updated;
        }
        _editing = false;
        _saving = false;
      });
      dialogSetState?.call(() {});
      if (_formDialogOpen) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      _updateForm(() => _saving = false, dialogSetState);
      _showError(
        'Unable to save discount. Run discounts.sql in Supabase and check the admin table policies. $error',
      );
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(wasEditing ? 'Discount updated.' : 'Discount added.'),
        ),
      );
  }

  Future<void> _toggleDiscount(_ProductDiscount discount) async {
    final client = widget.authClient;
    if (client == null) {
      _showError('Connect to the database before changing discounts.');
      return;
    }
    final enabled = !discount.enabled;
    try {
      await client
          .from('product_discounts')
          .update({'is_active': enabled})
          .eq('product_id', discount.product.id);
      if (!mounted) return;
      setState(() {
        final index = _discounts.indexOf(discount);
        if (index != -1) {
          _discounts[index] = discount.copyWith(enabled: enabled);
        }
      });
    } catch (error) {
      if (!mounted) return;
      _showError('Unable to update discount: $error');
    }
  }

  Future<void> _removeDiscount(_ProductDiscount discount) async {
    final client = widget.authClient;
    if (client == null) {
      _showError('Connect to the database before removing discounts.');
      return;
    }
    try {
      await client
          .from('product_discounts')
          .delete()
          .eq('product_id', discount.product.id);
      if (!mounted) return;
      setState(() {
        final index = _discounts.indexOf(discount);
        if (index != -1) {
          _discounts[index] = _ProductDiscount.empty(discount.product);
        }
      });
    } catch (error) {
      if (!mounted) return;
      _showError('Unable to remove discount: $error');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static String _dateForDatabase(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  Future<void> _showFormDialog() async {
    _formDialogOpen = true;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 28,
          ),
          backgroundColor: Theme.of(dialogContext).colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 12,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 820),
            child: _buildFormPanel(
              inDialog: true,
              dialogSetState: setDialogState,
            ),
          ),
        ),
      ),
    );
    _formDialogOpen = false;
  }

  Future<void> _pickDate({
    required bool start,
    StateSetter? dialogSetState,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: start ? _startDate : _endDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    _updateForm(() {
      if (start) {
        _startDate = picked;
        if (_endDate.isBefore(picked)) _endDate = picked;
      } else {
        _endDate = picked;
      }
    }, dialogSetState);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final showSidePanel = constraints.maxWidth >= 1500;
      final showAddDialog = !showSidePanel;
      final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(context, showAddDialog),
          const SizedBox(height: 18),
          _buildSummaryCards(),
          const SizedBox(height: 16),
          if (showSidePanel)
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _buildDiscountList(showAddButton: true)),
                  const SizedBox(width: 14),
                  SizedBox(width: 380, child: _buildFormPanel()),
                ],
              ),
            )
          else
            Expanded(child: _buildDiscountList(showAddButton: false)),
        ],
      );

      return Padding(
        padding: EdgeInsets.all(constraints.maxWidth < 600 ? 16 : 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1500),
            child: body,
          ),
        ),
      );
    },
  );

  Widget _buildHeader(BuildContext context, bool showAddDialog) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(Icons.sell_outlined, color: colors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Discounts',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Manage product promotions and special offers.',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
              ),
            ],
          ),
        ),
        if (showAddDialog)
          FilledButton.icon(
            onPressed: () => _beginAdd(openDialog: true),
            icon: const Icon(Icons.add),
            label: const Text('Add Discount'),
          ),
      ],
    );
  }

  Widget _buildSummaryCards() {
    final activeCount = _countStatus('Active');
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = constraints.maxWidth < 760 ? 2 : 4;
        final spacing = 12.0;
        final width = (constraints.maxWidth - spacing * (count - 1)) / count;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            _SummaryCard(
              width: width,
              title: 'Total Products',
              value: '${_products.length}',
              helper: 'In your catalog',
              icon: Icons.inventory_2_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            _SummaryCard(
              width: width,
              title: 'Active Discounts',
              value: '$activeCount',
              helper: 'Currently running',
              icon: Icons.sell_outlined,
              color: const Color(0xFF139C83),
            ),
            _SummaryCard(
              width: width,
              title: 'Scheduled',
              value: '${_countStatus('Scheduled')}',
              helper: 'Upcoming promotions',
              icon: Icons.calendar_month_outlined,
              color: const Color(0xFFED9A20),
            ),
            _SummaryCard(
              width: width,
              title: 'Expired',
              value: '${_countStatus('Expired')}',
              helper: 'Past promotions',
              icon: Icons.schedule_outlined,
              color: const Color(0xFFE45476),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDiscountList({required bool showAddButton}) {
    final discounts = _visibleDiscounts;
    return Column(
      children: [
        _buildFilters(showAddButton: showAddButton),
        const SizedBox(height: 12),
        Expanded(
          child: BouncyCard(
            clipBehavior: Clip.antiAlias,
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                Expanded(
                  child: discounts.isEmpty
                      ? _loadingProducts
                            ? const Center(child: CircularProgressIndicator())
                            : _productLoadError != null
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.error_outline, size: 28),
                                      const SizedBox(height: 8),
                                      Text(
                                        _productLoadError!,
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 8),
                                      OutlinedButton.icon(
                                        onPressed: _loadProducts,
                                        icon: const Icon(Icons.refresh),
                                        label: const Text('Retry'),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : _products.isEmpty
                            ? const Center(
                                child: Text('No catalog products found.'),
                              )
                            : const Center(
                                child: Text('No discounts match your search.'),
                              )
                      : SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minWidth: MediaQuery.sizeOf(context).width < 650
                                  ? 940
                                  : 680,
                            ),
                            child: SingleChildScrollView(
                              child: DataTable(
                                columnSpacing: 18,
                                horizontalMargin: 16,
                                headingRowHeight: 52,
                                headingRowColor: WidgetStatePropertyAll(
                                  Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerLow,
                                ),
                                dataRowMinHeight: 64,
                                dataRowMaxHeight: 72,
                                columns: const [
                                  DataColumn(
                                    label: _DiscountTableHeading(
                                      icon: Icons.inventory_2_outlined,
                                      label: 'Product',
                                    ),
                                  ),
                                  DataColumn(
                                    label: _DiscountTableHeading(
                                      icon: Icons.category_outlined,
                                      label: 'Category',
                                    ),
                                  ),
                                  DataColumn(
                                    label: _DiscountTableHeading(
                                      icon: Icons.sell_outlined,
                                      label: 'Original price',
                                    ),
                                  ),
                                  DataColumn(
                                    label: _DiscountTableHeading(
                                      icon: Icons.local_offer_outlined,
                                      label: 'Discount',
                                    ),
                                  ),
                                  DataColumn(
                                    label: _DiscountTableHeading(
                                      icon: Icons.price_check_outlined,
                                      label: 'Sale price',
                                    ),
                                  ),
                                  DataColumn(
                                    label: _DiscountTableHeading(
                                      icon: Icons.warehouse_outlined,
                                      label: 'Stock',
                                    ),
                                  ),
                                  DataColumn(
                                    label: _DiscountTableHeading(
                                      icon: Icons.calendar_month_outlined,
                                      label: 'Validity',
                                    ),
                                  ),
                                  DataColumn(
                                    label: _DiscountTableHeading(
                                      icon: Icons.bolt_outlined,
                                      label: 'Status',
                                    ),
                                  ),
                                  DataColumn(
                                    label: _DiscountTableHeading(
                                      icon: Icons.more_horiz_rounded,
                                      label: 'Actions',
                                    ),
                                  ),
                                ],
                                rows: discounts
                                    .map(
                                      (discount) => _buildDiscountRow(
                                        discount,
                                        openDialog: !showAddButton,
                                      ),
                                    )
                                    .toList(),
                              ),
                            ),
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Showing ${discounts.length} of ${_products.length} products',
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      if (discounts.isNotEmpty)
                        Icon(
                          Icons.chevron_left,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      if (discounts.isNotEmpty)
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '1',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      if (discounts.isNotEmpty)
                        Icon(
                          Icons.chevron_right,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  DataRow _buildDiscountRow(
    _ProductDiscount discount, {
    required bool openDialog,
  }) {
    final colors = Theme.of(context).colorScheme;
    final product = discount.product;
    final validity = discount.hasDiscount
        ? '${_shortDate(discount.startDate)} – ${_shortDate(discount.endDate)}'
        : '—';
    return DataRow(
      cells: [
        DataCell(
          SizedBox(
            width: 158,
            child: Row(
              children: [
                _ProductIcon(product: product, size: 34),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (product.model.isNotEmpty)
                        Text(
                          product.model,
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
        ),
        DataCell(
          SizedBox(
            width: 104,
            child: Text(
              product.category,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ),
        DataCell(Text(_money(product.price), style: _tableTextStyle)),
        DataCell(
          discount.hasDiscount
              ? _DiscountValueBadge(discount: discount)
              : const Text('—', style: _tableTextStyle),
        ),
        DataCell(
          discount.hasDiscount
              ? Text(
                  _money(discount.salePrice),
                  style: _tableTextStyle.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                )
              : const Text('—', style: _tableTextStyle),
        ),
        DataCell(Text('${product.stock}', style: _tableTextStyle)),
        DataCell(
          Text(
            validity,
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10),
          ),
        ),
        DataCell(_StatusBadge(status: discount.status)),
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: colors.primary.withValues(alpha: .12),
                  foregroundColor: colors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => _beginEdit(discount, openDialog: openDialog),
                icon: const Icon(Icons.edit_outlined, size: 15),
                label: const Text(
                  'Edit',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
              if (discount.hasDiscount)
                PopupMenuButton<String>(
                  tooltip: 'More actions',
                  padding: const EdgeInsets.only(left: 2),
                  iconSize: 20,
                  style: IconButton.styleFrom(
                    foregroundColor: colors.onSurfaceVariant,
                    visualDensity: VisualDensity.compact,
                  ),
                  onSelected: (action) {
                    if (action == 'toggle') {
                      _toggleDiscount(discount);
                    } else if (action == 'delete') {
                      _removeDiscount(discount);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'toggle',
                      child: Text(
                        discount.enabled
                            ? 'Pause discount'
                            : 'Activate discount',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Remove discount'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFilters({required bool showAddButton}) {
    final categories =
        _products.map((product) => product.category).toSet().toList()..sort();
    final colors = Theme.of(context).colorScheme;
    return BouncyCard(
      margin: EdgeInsets.zero,
      color: colors.surfaceContainerLow.withValues(alpha: .65),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 650;
            final search = TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Search products by name or model',
                prefixIcon: Icon(Icons.search_rounded),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
              ),
            );
            final category = DropdownButtonFormField<String>(
              initialValue: _categoryFilter,
              isExpanded: true,
              decoration: _filterInputDecoration(),
              items: [
                const DropdownMenuItem(
                  value: 'All categories',
                  child: Text('All Categories'),
                ),
                ...categories.map(
                  (value) => DropdownMenuItem(
                    value: value,
                    child: Text(value, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
              onChanged: (value) =>
                  setState(() => _categoryFilter = value ?? 'All categories'),
            );
            final status = DropdownButtonFormField<String>(
              initialValue: _statusFilter,
              isExpanded: true,
              decoration: _filterInputDecoration(),
              items: const [
                DropdownMenuItem(
                  value: 'All discounts',
                  child: Text('All Discounts'),
                ),
                DropdownMenuItem(value: 'Active', child: Text('Active')),
                DropdownMenuItem(value: 'Scheduled', child: Text('Scheduled')),
                DropdownMenuItem(value: 'Expired', child: Text('Expired')),
                DropdownMenuItem(value: 'Paused', child: Text('Paused')),
                DropdownMenuItem(
                  value: 'No discount',
                  child: Text('No discount'),
                ),
              ],
              onChanged: (value) =>
                  setState(() => _statusFilter = value ?? 'All discounts'),
            );
            if (compact) {
              return Column(
                children: [
                  search,
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _filterField(
                          icon: Icons.category_outlined,
                          label: 'Category',
                          child: category,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _filterField(
                          icon: Icons.filter_alt_outlined,
                          label: 'Discount status',
                          child: status,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 22),
                    child: search,
                  ),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: 168,
                  child: _filterField(
                    icon: Icons.category_outlined,
                    label: 'Category',
                    child: category,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 170,
                  child: _filterField(
                    icon: Icons.filter_alt_outlined,
                    label: 'Discount status',
                    child: status,
                  ),
                ),
                const SizedBox(width: 14),
                if (showAddButton) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 22),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 50),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => _beginAdd(),
                      icon: const Icon(Icons.add, size: 17),
                      label: const Text('Add Discount'),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _filterField({
    required IconData icon,
    required String label,
    required Widget child,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 7),
        child: Row(
          children: [
            Icon(icon, size: 14, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      child,
    ],
  );

  InputDecoration _filterInputDecoration() => InputDecoration(
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    filled: true,
    fillColor: Theme.of(context).colorScheme.surface,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(
        color: Theme.of(
          context,
        ).colorScheme.outlineVariant.withValues(alpha: .75),
      ),
    ),
  );

  Widget _buildFormPanel({bool inDialog = false, StateSetter? dialogSetState}) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(inDialog ? 24 : 18),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
      ),
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [colors.primary.withValues(alpha: .09), colors.surface],
              ),
            ),
            padding: EdgeInsets.fromLTRB(
              inDialog ? 22 : 16,
              inDialog ? 20 : 14,
              inDialog ? 14 : 10,
              inDialog ? 20 : 14,
            ),
            child: Row(
              children: [
                Container(
                  width: inDialog ? 44 : 34,
                  height: inDialog ? 44 : 34,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(inDialog ? 15 : 12),
                  ),
                  child: Icon(
                    Icons.sell_outlined,
                    color: colors.primary,
                    size: inDialog ? 22 : 20,
                  ),
                ),
                SizedBox(width: inDialog ? 14 : 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _editing ? 'Edit Discount' : 'Add Discount',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Set a product promotion for a selected period.',
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (inDialog)
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 19),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(inDialog ? 22 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _fieldLabel('Select Product', required: true),
                  DropdownButtonFormField<_DiscountProduct>(
                    initialValue: _selectedProduct,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      hintText: 'Choose a product',
                      prefixIcon: Icon(Icons.search, size: 19),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 15,
                      ),
                    ),
                    items: _products
                        .map(
                          (product) => DropdownMenuItem(
                            value: product,
                            child: Text(
                              product.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (product) {
                      if (product == null) return;
                      _updateForm(
                        () => _selectedProduct = product,
                        dialogSetState,
                      );
                    },
                  ),
                  if (_selectedProduct case final product?) ...[
                    const SizedBox(height: 8),
                    _SelectedProductCard(product: product),
                  ],
                  const SizedBox(height: 20),
                  _fieldLabel('Discount Type', required: true),
                  _buildDiscountKindSelector(dialogSetState: dialogSetState),
                  const SizedBox(height: 18),
                  _fieldLabel('Discount Value', required: true),
                  TextField(
                    controller: _valueController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => _updateForm(() {}, dialogSetState),
                    decoration: InputDecoration(
                      hintText: 'Enter discount value',
                      suffixText: _selectedKind == _DiscountKind.percentage
                          ? '%'
                          : '₱',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _DateField(
                          label: 'Start Date',
                          date: _startDate,
                          onPressed: () => _pickDate(
                            start: true,
                            dialogSetState: dialogSetState,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _DateField(
                          label: 'End Date',
                          date: _endDate,
                          onPressed: () => _pickDate(
                            start: false,
                            dialogSetState: dialogSetState,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _buildPricePreview(),
                  const SizedBox(height: 14),
                  Container(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: SwitchListTile.adaptive(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      value: _enabled,
                      onChanged: (value) =>
                          _updateForm(() => _enabled = value, dialogSetState),
                      title: const Text(
                        'Activate discount',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: const Text(
                        'Make this promotion visible to customers.',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Container(
            color: colors.surfaceContainerLow.withValues(alpha: .6),
            padding: EdgeInsets.all(inDialog ? 18 : 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      _updateForm(() => _editing = false, dialogSetState);
                      if (inDialog) Navigator.pop(context);
                    },
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _saving
                        ? null
                        : () => _saveDiscount(dialogSetState: dialogSetState),
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined, size: 17),
                    label: Text(
                      _saving
                          ? 'Saving...'
                          : _editing
                          ? 'Save Changes'
                          : 'Save Discount',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiscountKindSelector({StateSetter? dialogSetState}) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          _DiscountKindOption(
            label: 'Percentage (%)',
            icon: Icons.percent_rounded,
            selected: _selectedKind == _DiscountKind.percentage,
            onTap: () => _updateForm(
              () => _selectedKind = _DiscountKind.percentage,
              dialogSetState,
            ),
          ),
          const SizedBox(width: 4),
          _DiscountKindOption(
            label: 'Fixed Amount (₱)',
            icon: Icons.payments_outlined,
            selected: _selectedKind == _DiscountKind.fixed,
            onTap: () => _updateForm(
              () => _selectedKind = _DiscountKind.fixed,
              dialogSetState,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPricePreview() {
    final product = _selectedProduct;
    final value = double.tryParse(_valueController.text.trim()) ?? 0;
    final discountValue = _selectedKind == _DiscountKind.percentage
        ? (product?.price ?? 0) * value / 100
        : value;
    final salePrice = ((product?.price ?? 0) - discountValue)
        .clamp(0, product?.price ?? 0)
        .toDouble();
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primary.withValues(alpha: .08),
            colors.primary.withValues(alpha: .025),
          ],
        ),
        border: Border.all(color: colors.primary.withValues(alpha: .14)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.sell_outlined, size: 17, color: colors.primary),
              const SizedBox(width: 7),
              Text(
                'Price preview',
                style: TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _priceLine(
            'Original Price',
            product == null ? '—' : _money(product.price),
          ),
          const SizedBox(height: 7),
          _priceLine(
            'Discount',
            product == null ? '—' : '−${_money(discountValue)}',
            valueColor: const Color(0xFF139C83),
          ),
          const Divider(height: 18),
          _priceLine(
            'Sale Price',
            product == null ? '—' : _money(salePrice),
            bold: true,
            valueColor: colors.primary,
          ),
        ],
      ),
    );
  }

  Widget _priceLine(
    String label,
    String value, {
    bool bold = false,
    Color? valueColor,
  }) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: TextStyle(
            fontSize: bold ? 11 : 10,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
          ),
        ),
      ),
      Text(
        value,
        style: TextStyle(
          fontSize: bold ? 15 : 10,
          fontWeight: FontWeight.w800,
          color: valueColor,
        ),
      ),
    ],
  );

  Widget _fieldLabel(String label, {bool required = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text.rich(
      TextSpan(
        text: label,
        children: [
          if (required)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: Color(0xFFE45476)),
            ),
        ],
      ),
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );

  static String _money(double value) {
    final amount = value.round().toString();
    final formatted = amount.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]},',
    );
    return '₱$formatted';
  }

  static String _numberText(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';

  static String _shortDate(DateTime value) =>
      '${_month(value.month)} ${value.day}';

  static String _month(int month) => const [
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
  ][month - 1];

  static const _tableTextStyle = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w700,
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.width,
    required this.title,
    required this.value,
    required this.helper,
    required this.icon,
    required this.color,
  });

  final double width;
  final String title;
  final String value;
  final String helper;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: 92,
    child: BouncyCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 17),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    helper,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 10,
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

class _ProductIcon extends StatelessWidget {
  const _ProductIcon({required this.product, this.size = 38});

  final _DiscountProduct product;
  final double size;

  @override
  Widget build(BuildContext context) {
    final imageUrl = product.imageUrl?.trim();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: imageUrl == null || imageUrl.isEmpty
          ? _fallback(context)
          : Image.network(
              imageUrl,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => _fallback(context),
            ),
    );
  }

  Widget _fallback(BuildContext context) => Icon(
    product.icon,
    color: Theme.of(context).colorScheme.primary.withValues(alpha: .8),
    size: size * .55,
  );
}

class _DiscountTableHeading extends StatelessWidget {
  const _DiscountTableHeading({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 14, color: colors.primary),
        ),
        const SizedBox(width: 7),
        Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: colors.onSurface,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: .15,
          ),
        ),
      ],
    );
  }
}

class _DiscountValueBadge extends StatelessWidget {
  const _DiscountValueBadge({required this.discount});

  final _ProductDiscount discount;

  @override
  Widget build(BuildContext context) {
    final percentage = discount.kind == _DiscountKind.percentage;
    final color = percentage
        ? const Color(0xFF139C83)
        : const Color(0xFF397BE6);
    final value = percentage
        ? '${discount.value.toStringAsFixed(discount.value % 1 == 0 ? 0 : 1)}%'
        : '₱${discount.value.round()}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        value,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 10,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'Active' => const Color(0xFF139C83),
      'Scheduled' => const Color(0xFFED9A20),
      'Expired' => const Color(0xFFE45476),
      _ => Theme.of(context).colorScheme.onSurfaceVariant,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 10,
        ),
      ),
    );
  }
}

class _SelectedProductCard extends StatelessWidget {
  const _SelectedProductCard({required this.product});

  final _DiscountProduct product;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(9),
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        _ProductIcon(product: product, size: 46),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 10,
                ),
              ),
              Text(
                product.category,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${_DiscountsPageState._money(product.price)}  ·  Stock: ${product.stock}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.date,
    required this.onPressed,
  });

  final String label;
  final DateTime date;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          '$label *',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
      OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.calendar_month_outlined, size: 17),
        label: Text(
          '${date.month}/${date.day}/${date.year}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11),
        ),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.centerLeft,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ],
  );
}

class _DiscountKindOption extends StatelessWidget {
  const _DiscountKindOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(11),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
              decoration: BoxDecoration(
                color: selected
                    ? colors.primary.withValues(alpha: .14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: selected ? colors.primary : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: selected ? colors.primary : colors.onSurface,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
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
}
