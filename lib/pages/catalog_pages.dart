import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme.dart';
import '../widgets/bouncy_card.dart';
import '../widgets/shared.dart';

class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key, this.authClient});
  final SupabaseClient? authClient;
  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  final items = <ProductRecord>[];
  bool loading = true;
  String? loadError;
  String selectedCategory = 'All categories';
  String searchQuery = '';
  String selectedSort = 'Recently added';
  final searchController = TextEditingController();

  static const categories = [
    'Refrigeration',
    'Television & Entertainment',
    'Laundry Appliances',
    'Air Conditioning',
    'Fans & Cooling',
    'Kitchen Appliances',
    'Cleaning Appliances',
    'Water Appliances',
    'Cooking Appliances',
    'Lighting & Electrical',
    'Home Appliances',
    'Computer & Electronics',
  ];

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    if (widget.authClient == null) {
      if (mounted) setState(() => loading = false);
      return;
    }
    try {
      final rows = await widget.authClient!
          .from('products')
          .select()
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        items
          ..clear()
          ..addAll(rows.map(ProductRecord.fromMap));
        loading = false;
        loadError = null;
      });
    } catch (_) {
      if (mounted)
        setState(() {
          loading = false;
          loadError = 'Unable to load products.';
        });
    }
  }

  Future<void> _showProductForm({ProductRecord? existing}) async {
    final formKey = GlobalKey<FormState>();
    final model = TextEditingController(text: existing?.model ?? '');
    final image = TextEditingController(text: existing?.image ?? '');
    final description = TextEditingController(
      text: existing?.description ?? '',
    );
    final price = TextEditingController(text: existing?.price.toString() ?? '');
    final stock = TextEditingController(
      text: existing?.stock.toString() ?? '0',
    );
    Uint8List? selectedImageBytes;
    String? selectedImageName;
    String? category = existing?.category;
    final picker = ImagePicker();

    final product = await showDialog<ProductRecord>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(
              existing == null ? 'Add product' : 'Update product',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            content: SizedBox(
              width: 520,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) => Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, 12 * (1 - value)),
                    child: child,
                  ),
                ),
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: model,
                                decoration: const InputDecoration(
                                  labelText: 'Model *',
                                  prefixIcon: Icon(
                                    Icons.devices_other_outlined,
                                  ),
                                ),
                                validator: _required('Enter the product model'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: category,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Category *',
                                  prefixIcon: Icon(Icons.grid_view_rounded),
                                ),
                                items: categories
                                    .map(
                                      (value) => DropdownMenuItem(
                                        value: value,
                                        child: Text(
                                          value,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (value) =>
                                    setDialogState(() => category = value),
                                validator: (value) =>
                                    value == null ? 'Select a category' : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        StatefulBuilder(
                          builder: (context, setPreviewState) => Column(
                            children: [
                              if (selectedImageBytes != null) ...[
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.memory(
                                    selectedImageBytes!,
                                    height: 150,
                                    width: double.infinity,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: image,
                                      decoration: const InputDecoration(
                                        labelText: 'Image URL',
                                        prefixIcon: Icon(Icons.image_outlined),
                                      ),
                                      validator: (value) =>
                                          selectedImageBytes == null &&
                                              (value == null ||
                                                  value.trim().isEmpty)
                                          ? 'Choose an image or provide a URL'
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton.filled(
                                    tooltip: 'Choose image from gallery',
                                    onPressed: () async {
                                      final picked = await picker.pickImage(
                                        source: ImageSource.gallery,
                                        imageQuality: 85,
                                      );
                                      if (picked == null) return;
                                      selectedImageBytes = await picked
                                          .readAsBytes();
                                      selectedImageName = picked.name;
                                      image.text = picked.path;
                                      setPreviewState(() {});
                                    },
                                    icon: const Icon(
                                      Icons.photo_library_outlined,
                                    ),
                                  ),
                                ],
                              ),
                              if (selectedImageName != null)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      'Selected: $selectedImageName',
                                      style: TextStyle(
                                        color: Colors.grey[600],
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: description,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Description *',
                            alignLabelWithHint: true,
                            prefixIcon: Icon(Icons.notes_outlined),
                          ),
                          validator: _required('Enter a product description'),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: price,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  labelText: 'Price *',
                                  prefixIcon: Icon(Icons.payments_outlined),
                                  prefixText: '₱ ',
                                ),
                                validator: (value) {
                                  final amount = double.tryParse(
                                    value?.trim() ?? '',
                                  );
                                  return amount == null || amount <= 0
                                      ? 'Enter a price greater than zero'
                                      : null;
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                controller: stock,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Stock *',
                                  prefixIcon: Icon(Icons.inventory_2_outlined),
                                  suffixText: 'units',
                                ),
                                validator: (value) {
                                  final quantity = int.tryParse(
                                    value?.trim() ?? '',
                                  );
                                  return quantity == null || quantity < 0
                                      ? 'Enter 0 or more'
                                      : null;
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (!formKey.currentState!.validate()) return;
                  Navigator.pop(
                    context,
                    ProductRecord(
                      model: model.text.trim(),
                      category: category!,
                      image: image.text.trim(),
                      imageBytes: selectedImageBytes,
                      description: description.text.trim(),
                      price: double.parse(price.text.trim()),
                      stock: int.parse(stock.text.trim()),
                    ),
                  );
                },
                child: Text(existing == null ? 'Add product' : 'Save changes'),
              ),
            ],
          );
        },
      ),
    );

    if (product == null || !mounted) return;
    if (widget.authClient == null) {
      setState(() {
        if (existing == null) {
          items.add(product);
        } else {
          final index = items.indexWhere((item) => item.id == existing.id);
          if (index >= 0) items[index] = product.copyWith(id: existing.id);
        }
      });
      return;
    }
    try {
      var savedProduct = product;
      if (product.imageBytes != null) {
        final extension = product.image.split('.').last.toLowerCase();
        final path = '${DateTime.now().microsecondsSinceEpoch}.$extension';
        await widget.authClient!.storage
            .from('product-images')
            .uploadBinary(
              path,
              product.imageBytes!,
              fileOptions: FileOptions(
                contentType: _imageContentType(extension),
              ),
            );
        savedProduct = product.copyWith(
          image: widget.authClient!.storage
              .from('product-images')
              .getPublicUrl(path),
        );
      }
      final row = existing == null
          ? await widget.authClient!
                .from('products')
                .insert(savedProduct.toMap())
                .select()
                .single()
          : await widget.authClient!
                .from('products')
                .update(savedProduct.toMap())
                .eq('id', existing.id!)
                .select()
                .single();
      if (mounted) {
        setState(() {
          final updated = ProductRecord.fromMap(row);
          if (existing == null) {
            items.insert(0, updated);
          } else {
            final index = items.indexWhere((item) => item.id == existing.id);
            if (index >= 0) {
              items[index] = updated;
            }
          }
        });
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              existing == null
                  ? 'Unable to save product.'
                  : 'Unable to update product.',
            ),
          ),
        );
    }
  }

  Future<void> _deleteProduct(ProductRecord product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove product?'),
        content: Text(
          'Remove ${product.model} from the catalog and inventory?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      if (widget.authClient != null) {
        await widget.authClient!
            .from('products')
            .delete()
            .eq('id', product.id!);
      }
      if (mounted)
        setState(() => items.removeWhere((item) => item.id == product.id));
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to remove product.')),
        );
    }
  }

  String _imageContentType(String extension) {
    switch (extension) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      default:
        return 'image/jpeg';
    }
  }

  String? Function(String?) _required(String message) =>
      (value) => value == null || value.trim().isEmpty ? message : null;

  List<ProductRecord> get visibleItems {
    final query = searchQuery.trim().toLowerCase();
    final filteredItems = items.where((product) {
      final matchesCategory =
          selectedCategory == 'All categories' ||
          product.category == selectedCategory;
      final matchesQuery =
          query.isEmpty ||
          product.model.toLowerCase().contains(query) ||
          product.category.toLowerCase().contains(query);
      return matchesCategory && matchesQuery;
    }).toList();
    switch (selectedSort) {
      case 'Name A–Z':
        filteredItems.sort(
          (first, second) =>
              first.model.toLowerCase().compareTo(second.model.toLowerCase()),
        );
      case 'Price: low to high':
        filteredItems.sort(
          (first, second) => first.price.compareTo(second.price),
        );
      case 'Price: high to low':
        filteredItems.sort(
          (first, second) => second.price.compareTo(first.price),
        );
      case 'Stock: low to high':
        filteredItems.sort(
          (first, second) => first.stock.compareTo(second.stock),
        );
    }
    return filteredItems;
  }

  void _showProductDetails(ProductRecord product) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 900,
            maxHeight: MediaQuery.sizeOf(context).height * .9,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 900,
                  height: 420,
                  child: InteractiveViewer(
                    minScale: 1,
                    maxScale: 4,
                    child: ProductImage(
                      image: product.image,
                      imageBytes: product.imageBytes,
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.category.toUpperCase(),
                        style: const TextStyle(
                          color: amber,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        product.model,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        product.description,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyLarge?.copyWith(height: 1.5),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '₱${product.price.toStringAsFixed(2)}',
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          Chip(
                            avatar: const Icon(
                              Icons.check_circle,
                              size: 17,
                              color: Color(0xFF247A58),
                            ),
                            label: Text('In stock · ${product.stock}'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Close'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToolbar() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final categoryFilter = _CategoryPicker(
          value: selectedCategory,
          categories: ['All categories', ...categories],
          onChanged: (value) => setState(() => selectedCategory = value),
        );
        final sortButton = PopupMenuButton<String>(
          tooltip: 'Sort products',
          initialValue: selectedSort,
          onSelected: (value) => setState(() => selectedSort = value),
          constraints: const BoxConstraints(maxHeight: 400, minWidth: 250),
          offset: const Offset(0, 8),
          color: Theme.of(context).colorScheme.surface,
          elevation: 10,
          shadowColor: Theme.of(
            context,
          ).colorScheme.shadow.withValues(alpha: .2),
          surfaceTintColor: Theme.of(
            context,
          ).colorScheme.primary.withValues(alpha: .035),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          itemBuilder: (context) => [
            PopupMenuItem<String>(
              value: 'Recently added',
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: _SortMenuItem(
                label: 'Recently added',
                icon: Icons.schedule_rounded,
                selected: selectedSort == 'Recently added',
              ),
            ),
            PopupMenuItem<String>(
              value: 'Name A–Z',
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: _SortMenuItem(
                label: 'Name A–Z',
                icon: Icons.sort_by_alpha_rounded,
                selected: selectedSort == 'Name A–Z',
              ),
            ),
            PopupMenuItem<String>(
              value: 'Price: low to high',
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: _SortMenuItem(
                label: 'Price: low to high',
                icon: Icons.trending_up_rounded,
                selected: selectedSort == 'Price: low to high',
              ),
            ),
            PopupMenuItem<String>(
              value: 'Price: high to low',
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: _SortMenuItem(
                label: 'Price: high to low',
                icon: Icons.trending_down_rounded,
                selected: selectedSort == 'Price: high to low',
              ),
            ),
            PopupMenuItem<String>(
              value: 'Stock: low to high',
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: _SortMenuItem(
                label: 'Stock: low to high',
                icon: Icons.inventory_2_outlined,
                selected: selectedSort == 'Stock: low to high',
              ),
            ),
          ],
          child: _SortPickerButton(value: selectedSort),
        );
        final addButton = FilledButton.icon(
          onPressed: () => _showProductForm(),
          icon: const Icon(Icons.add),
          label: const Text('Add product'),
        );
        final searchField = TextField(
          controller: searchController,
          onChanged: (value) => setState(() => searchQuery = value),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Search products',
            suffixIcon: searchQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      searchController.clear();
                      setState(() => searchQuery = '');
                    },
                    icon: const Icon(Icons.close),
                  ),
          ),
        );

        if (constraints.maxWidth < 680) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              searchField,
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: categoryFilter),
                  const SizedBox(width: 8),
                  Expanded(child: sortButton),
                ],
              ),
              const SizedBox(height: 10),
              addButton,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: searchField),
            const SizedBox(width: 12),
            SizedBox(width: 215, child: categoryFilter),
            const SizedBox(width: 10),
            SizedBox(width: 190, child: sortButton),
            const SizedBox(width: 10),
            addButton,
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalStocks = items.fold<int>(
      0,
      (total, product) => total + product.stock,
    );
    return PageFrame(
      title: 'Manage products',
      subtitle: 'Review your catalog, stock levels, and product details.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900
                  ? 5
                  : constraints.maxWidth >= 720
                  ? 4
                  : constraints.maxWidth >= 460
                  ? 2
                  : 1;
              const spacing = 12.0;
              final statWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              final stats = [
                _CatalogStat(
                  label: 'Products listed',
                  value: '${items.length}',
                  icon: Icons.inventory_2_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                _CatalogStat(
                  label: 'Categories',
                  value: '${items.map((item) => item.category).toSet().length}',
                  icon: Icons.grid_view_rounded,
                  color: const Color(0xFF4266A7),
                ),
                _CatalogStat(
                  label: 'Total stocks',
                  value: '$totalStocks',
                  icon: Icons.warehouse_outlined,
                  color: const Color(0xFF247A8A),
                ),
                _CatalogStat(
                  label: 'Low stock',
                  value:
                      '${items.where((item) => item.stock > 0 && item.stock <= 5).length}',
                  icon: Icons.warning_amber_rounded,
                  color: const Color(0xFFB06B16),
                ),
                _CatalogStat(
                  label: 'Out of stock',
                  value: '${items.where((item) => item.stock == 0).length}',
                  icon: Icons.remove_shopping_cart_outlined,
                  color: const Color(0xFFB95037),
                ),
              ];
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final stat in stats)
                    SizedBox(width: statWidth, child: stat),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          _buildToolbar(),
          const SizedBox(height: 16),
          if (loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: SizedBox.square(
                  dimension: 40,
                  child: CircularProgressIndicator(),
                ),
              ),
            ),
          if (loadError != null)
            Padding(padding: const EdgeInsets.all(20), child: Text(loadError!)),
          if (!loading && loadError == null) ...[
            if (visibleItems.isEmpty)
              BouncyCard(
                child: Padding(
                  padding: const EdgeInsets.all(30),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 34,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 8),
                        const Text('No products match these filters.'),
                      ],
                    ),
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 720) {
                    return Column(
                      children: [
                        for (final product in visibleItems)
                          _ProductMobileCard(
                            product: product,
                            onTap: () => _showProductDetails(product),
                            onEdit: () => _showProductForm(existing: product),
                            onDelete: () => _deleteProduct(product),
                          ),
                      ],
                    );
                  }
                  return _ProductsTable(
                    products: visibleItems,
                    onTap: _showProductDetails,
                    onEdit: (product) => _showProductForm(existing: product),
                    onDelete: _deleteProduct,
                  );
                },
              ),
          ],
        ],
      ),
    );
  }
}

class _CatalogStat extends StatelessWidget {
  const _CatalogStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 74),
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 19),
        ),
        const SizedBox(width: 10),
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
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ProductsTable extends StatelessWidget {
  const _ProductsTable({
    required this.products,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final List<ProductRecord> products;
  final ValueChanged<ProductRecord> onTap;
  final ValueChanged<ProductRecord> onEdit;
  final ValueChanged<ProductRecord> onDelete;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final tableWidth = constraints.maxWidth < 960
          ? 900.0
          : constraints.maxWidth;
      return BouncyCard(
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            child: Column(
              children: [
                Container(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  child: const Row(
                    children: [
                      _ProductTableHeading(label: 'PRODUCT', flex: 4),
                      _ProductTableHeading(label: 'CATEGORY', flex: 2),
                      _ProductTableHeading(label: 'PRICE', flex: 2),
                      _ProductTableHeading(label: 'STOCK', flex: 1),
                      _ProductTableHeading(label: 'STATUS', flex: 1),
                      SizedBox(width: 96),
                    ],
                  ),
                ),
                for (var index = 0; index < products.length; index++) ...[
                  _ProductTableRow(
                    product: products[index],
                    onTap: () => onTap(products[index]),
                    onEdit: () => onEdit(products[index]),
                    onDelete: () => onDelete(products[index]),
                  ),
                  if (index < products.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _ProductTableHeading extends StatelessWidget {
  const _ProductTableHeading({required this.label, required this.flex});

  final String label;
  final int flex;

  @override
  Widget build(BuildContext context) => Expanded(
    flex: flex,
    child: Text(
      label,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontSize: 10,
        fontWeight: FontWeight.w800,
        letterSpacing: .7,
      ),
    ),
  );
}

class _ProductTableRow extends StatelessWidget {
  const _ProductTableRow({
    required this.product,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final ProductRecord product;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Expanded(
                flex: 4,
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: ProductImage(
                        image: product.image,
                        imageBytes: product.imageBytes,
                        width: 48,
                        height: 48,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.model,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.onSurface,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (product.description.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              product.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    product.category,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  '₱${product.price.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                flex: 1,
                child: Text(
                  '${product.stock}',
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                flex: 1,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _ProductStatusBadge(stock: product.stock),
                ),
              ),
              SizedBox(
                width: 96,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Edit product',
                      visualDensity: VisualDensity.compact,
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 19),
                    ),
                    IconButton(
                      tooltip: 'Remove product',
                      visualDensity: VisualDensity.compact,
                      onPressed: onDelete,
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.red,
                        size: 19,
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
}

class _ProductMobileCard extends StatelessWidget {
  const _ProductMobileCard({
    required this.product,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final ProductRecord product;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return BouncyCard(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: ProductImage(
                      image: product.image,
                      imageBytes: product.imageBytes,
                      width: 62,
                      height: 62,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.model,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurface,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          product.category,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '₱${product.price.toStringAsFixed(2)}',
                    style: TextStyle(
                      color: colors.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
            child: Row(
              children: [
                Text(
                  product.stock == 0
                      ? 'Out of stock'
                      : product.stock <= 5
                      ? 'Low stock · ${product.stock}'
                      : '${product.stock} in stock',
                  style: TextStyle(
                    color: _productStockColor(product.stock),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                _ProductStatusBadge(stock: product.stock),
                const Spacer(),
                IconButton(
                  tooltip: 'Edit product',
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 19),
                ),
                IconButton(
                  tooltip: 'Remove product',
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.red,
                    size: 19,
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

class _ProductStatusBadge extends StatelessWidget {
  const _ProductStatusBadge({required this.stock});

  final int stock;

  @override
  Widget build(BuildContext context) {
    final color = _productStockColor(stock);
    final label = stock == 0
        ? 'Out'
        : stock <= 5
        ? 'Low'
        : 'In stock';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

Color _productStockColor(int stock) => stock == 0
    ? const Color(0xFFB95037)
    : stock <= 5
    ? const Color(0xFFB06B16)
    : const Color(0xFF0E796D);

class _SortPickerButton extends StatelessWidget {
  const _SortPickerButton({required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      decoration: BoxDecoration(
        color: colors.primary.withValues(
          alpha: Theme.of(context).brightness == Brightness.dark ? .18 : .06,
        ),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.primary.withValues(alpha: .22)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: .11),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              _sortOptionIcon(value),
              size: 18,
              color: colors.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SORT BY',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .8,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.expand_more_rounded, color: colors.primary, size: 21),
        ],
      ),
    );
  }
}

class _SortMenuItem extends StatelessWidget {
  const _SortMenuItem({
    required this.label,
    required this.icon,
    required this.selected,
  });

  final String label;
  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final itemColor = selected ? colors.primary : colors.onSurfaceVariant;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: selected
            ? colors.primary.withValues(alpha: .09)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: itemColor),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? colors.primary : colors.onSurface,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
          if (selected)
            Icon(Icons.check_circle_rounded, size: 18, color: colors.primary),
        ],
      ),
    );
  }
}

IconData _sortOptionIcon(String value) {
  switch (value) {
    case 'Name A–Z':
      return Icons.sort_by_alpha_rounded;
    case 'Price: low to high':
      return Icons.trending_up_rounded;
    case 'Price: high to low':
      return Icons.trending_down_rounded;
    case 'Stock: low to high':
      return Icons.inventory_2_outlined;
    default:
      return Icons.schedule_rounded;
  }
}

class _CategoryPicker extends StatelessWidget {
  const _CategoryPicker({
    required this.value,
    required this.categories,
    required this.onChanged,
  });

  final String value;
  final List<String> categories;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final selectedColor = colors.primary;
    return PopupMenuButton<String>(
      tooltip: 'Filter by category',
      initialValue: value,
      onSelected: onChanged,
      constraints: const BoxConstraints(maxHeight: 520, minWidth: 260),
      offset: const Offset(0, 8),
      color: colors.surface,
      elevation: 10,
      shadowColor: colors.shadow.withValues(alpha: .2),
      surfaceTintColor: colors.primary.withValues(alpha: .035),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
      itemBuilder: (context) => [
        for (final category in categories)
          PopupMenuItem<String>(
            value: category,
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            child: Builder(
              builder: (context) {
                final selected = category == value;
                final categoryColor = selected
                    ? selectedColor
                    : colors.onSurfaceVariant;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? selectedColor.withValues(alpha: .09)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _categoryIcon(category),
                        size: 18,
                        color: categoryColor,
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          category,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected ? selectedColor : colors.onSurface,
                            fontSize: 13,
                            fontWeight: selected
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      if (selected)
                        Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: selectedColor,
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: colors.primary.withValues(
            alpha: Theme.of(context).brightness == Brightness.dark ? .18 : .06,
          ),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: colors.primary.withValues(alpha: .22)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: .11),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                _categoryIcon(value),
                size: 18,
                color: colors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CATEGORY',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .8,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.expand_more_rounded, color: colors.primary, size: 21),
          ],
        ),
      ),
    );
  }
}

IconData _categoryIcon(String category) {
  if (category == 'All categories') return Icons.grid_view_rounded;
  if (category.contains('Refrigeration')) return Icons.kitchen_outlined;
  if (category.contains('Television') || category.contains('Computer')) {
    return Icons.devices_rounded;
  }
  if (category.contains('Laundry') || category.contains('Cleaning')) {
    return Icons.local_laundry_service_outlined;
  }
  if (category.contains('Air') ||
      category.contains('Fans') ||
      category.contains('Cooling')) {
    return Icons.air_rounded;
  }
  if (category.contains('Kitchen') || category.contains('Cooking')) {
    return Icons.soup_kitchen_outlined;
  }
  if (category.contains('Water')) return Icons.water_drop_outlined;
  if (category.contains('Lighting') || category.contains('Electrical')) {
    return Icons.lightbulb_outline_rounded;
  }
  return Icons.home_work_outlined;
}

class ProductImage extends StatelessWidget {
  const ProductImage({
    super.key,
    required this.image,
    this.imageBytes,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });
  final String image;
  final Uint8List? imageBytes;
  final double? width;
  final double? height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (imageBytes != null)
      return Image.memory(imageBytes!, width: width, height: height, fit: fit);
    final isNetworkImage =
        image.startsWith('http://') || image.startsWith('https://');
    if (isNetworkImage) {
      return Image.network(
        image,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (context, error, stackTrace) => _placeholder(context),
      );
    }
    return _placeholder(context);
  }

  Widget _placeholder(BuildContext context) => Container(
    width: width,
    height: height,
    color: const Color(0xFFE8ECF2),
    child: Center(
      child: Icon(
        Icons.image_outlined,
        color: Theme.of(context).colorScheme.primary,
        size: 42,
      ),
    ),
  );
}

class ProductRecord {
  const ProductRecord({
    this.id,
    required this.model,
    required this.category,
    required this.image,
    this.imageBytes,
    required this.description,
    required this.price,
    this.stock = 0,
  });
  final String? id;
  final String model;
  final String category;
  final String image;
  final Uint8List? imageBytes;
  final String description;
  final double price;
  final int stock;

  factory ProductRecord.fromMap(Map<String, dynamic> row) => ProductRecord(
    id: row['id'] as String?,
    model: row['model'] as String,
    category: row['category'] as String,
    image: (row['image_url'] as String?) ?? '',
    description: row['description'] as String,
    price: (row['price'] as num).toDouble(),
    stock: (row['stock'] as num?)?.toInt() ?? 0,
  );

  Map<String, dynamic> toMap() => {
    'model': model,
    'category': category,
    'image_url': image.isEmpty ? null : image,
    'description': description,
    'price': price,
    'stock': stock,
  };

  ProductRecord copyWith({String? id, String? image}) => ProductRecord(
    id: id ?? this.id,
    model: model,
    category: category,
    image: image ?? this.image,
    imageBytes: imageBytes,
    description: description,
    price: price,
    stock: stock,
  );
}

class InventoryPage extends StatefulWidget {
  const InventoryPage({super.key, this.authClient});
  final SupabaseClient? authClient;
  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  static const categories = [
    'Refrigeration',
    'Television & Entertainment',
    'Laundry Appliances',
    'Air Conditioning',
    'Fans & Cooling',
    'Kitchen Appliances',
    'Cleaning Appliances',
    'Water Appliances',
    'Cooking Appliances',
    'Lighting & Electrical',
    'Home Appliances',
    'Computer & Electronics',
  ];
  String selectedCategory = 'All categories';
  String selectedStockStatus = 'All stock';
  String searchQuery = '';
  final products = <InventoryRecord>[];
  bool loading = true;
  String? loadError;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    if (widget.authClient == null) {
      if (mounted) setState(() => loading = false);
      return;
    }
    try {
      final rows = await widget.authClient!
          .from('products')
          .select()
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        products
          ..clear()
          ..addAll(
            rows.map(
              (row) => InventoryRecord(
                id: row['id'] as String?,
                model: row['model'] as String,
                category: row['category'] as String,
                image: (row['image_url'] as String?) ?? '',
                price: (row['price'] as num?)?.toDouble() ?? 0,
                stock: (row['stock'] as num?)?.toInt() ?? 0,
              ),
            ),
          );
        loading = false;
        loadError = null;
      });
    } catch (_) {
      if (mounted)
        setState(() {
          loading = false;
          loadError = 'Unable to load inventory.';
        });
    }
  }

  List<InventoryRecord> get visibleProducts =>
      _filteredProducts.where((product) {
        final matchesCategory =
            selectedCategory == 'All categories' ||
            product.category == selectedCategory;
        final matchesStock = switch (selectedStockStatus) {
          'Healthy' => product.stock > 5,
          'Low stock' => product.stock > 0 && product.stock <= 5,
          'Out of stock' => product.stock == 0,
          _ => true,
        };
        return matchesCategory && matchesStock;
      }).toList();

  List<InventoryRecord> get _filteredProducts {
    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) return products;
    return products
        .where(
          (product) =>
              product.model.toLowerCase().contains(query) ||
              product.category.toLowerCase().contains(query),
        )
        .toList();
  }

  Future<void> _editStock(InventoryRecord product) async {
    final controller = TextEditingController(text: product.stock.toString());
    final formKey = GlobalKey<FormState>();
    final value = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Update stock · ${product.model}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Stock quantity',
              suffixText: 'units',
            ),
            validator: (input) {
              final quantity = int.tryParse(input?.trim() ?? '');
              return quantity == null || quantity < 0
                  ? 'Enter a whole number of 0 or more'
                  : null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate())
                Navigator.pop(context, int.parse(controller.text.trim()));
            },
            child: const Text('Save stock'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;
    if (widget.authClient == null) {
      setState(() => product.stock = value);
      return;
    }
    try {
      await widget.authClient!
          .from('products')
          .update({'stock': value})
          .eq('id', product.id!);
      if (mounted) setState(() => product.stock = value);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to update stock.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) => PageFrame(
    title: 'Inventory',
    subtitle: 'Track stock health and adjust quantities as products move.',
    child: loading
        ? const Center(child: CircularProgressIndicator())
        : loadError != null
        ? Center(child: Text(loadError!))
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _inventoryStats(context),
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, constraints) {
                  final categoryFilter = _CategoryPicker(
                    value: selectedCategory,
                    categories: ['All categories', ...categories],
                    onChanged: (value) =>
                        setState(() => selectedCategory = value),
                  );
                  final searchField = TextField(
                    onChanged: (value) => setState(() => searchQuery = value),
                    decoration: InputDecoration(
                      hintText: 'Search model or category',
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
                  if (constraints.maxWidth >= 620) {
                    return Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 12),
                        SizedBox(width: 230, child: categoryFilter),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      searchField,
                      const SizedBox(height: 10),
                      categoryFilter,
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final status in [
                    'All stock',
                    'Healthy',
                    'Low stock',
                    'Out of stock',
                  ])
                    ChoiceChip(
                      label: Text(status),
                      selected: selectedStockStatus == status,
                      onSelected: (_) =>
                          setState(() => selectedStockStatus = status),
                      selectedColor: status == 'Out of stock'
                          ? Theme.of(context).colorScheme.errorContainer
                          : status == 'Low stock'
                          ? Theme.of(context).colorScheme.tertiaryContainer
                          : Theme.of(context).colorScheme.primaryContainer,
                      side: BorderSide.none,
                      labelStyle: TextStyle(
                        color: selectedStockStatus == status
                            ? Theme.of(context).colorScheme.onSurface
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Stock register',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            '${visibleProducts.length} shown',
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    if (visibleProducts.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.inventory_2_outlined,
                              color: Color(0xFF9AAAB8),
                              size: 30,
                            ),
                            const SizedBox(height: 8),
                            const Text('No inventory matches these filters.'),
                            TextButton(
                              onPressed: () => setState(() {
                                searchQuery = '';
                                selectedCategory = 'All categories';
                                selectedStockStatus = 'All stock';
                              }),
                              child: const Text('Clear filters'),
                            ),
                          ],
                        ),
                      )
                    else
                      ...visibleProducts.asMap().entries.map((entry) {
                        final isLast = entry.key == visibleProducts.length - 1;
                        return Column(
                          children: [
                            TweenAnimationBuilder<double>(
                              key: ValueKey(
                                entry.value.id ?? entry.value.model,
                              ),
                              tween: Tween(begin: 0, end: 1),
                              duration: Duration(
                                milliseconds:
                                    220 + (entry.key * 45).clamp(0, 250),
                              ),
                              curve: Curves.easeOutCubic,
                              builder: (context, value, child) => Opacity(
                                opacity: value,
                                child: Transform.translate(
                                  offset: Offset(0, 8 * (1 - value)),
                                  child: child,
                                ),
                              ),
                              child: _inventoryRow(entry.value),
                            ),
                            if (!isLast) const Divider(height: 1, indent: 16),
                          ],
                        );
                      }),
                  ],
                ),
              ),
            ],
          ),
  );

  Widget _inventoryStats(BuildContext context) {
    final totalStock = products.fold<int>(
      0,
      (total, product) => total + product.stock,
    );
    final categoryCount = products
        .map((product) => product.category)
        .toSet()
        .length;
    final lowStock = products
        .where((product) => product.stock > 0 && product.stock <= 5)
        .length;
    final outOfStock = products.where((product) => product.stock == 0).length;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1100
            ? 5
            : constraints.maxWidth >= 760
            ? 3
            : constraints.maxWidth >= 480
            ? 2
            : 1;
        const spacing = 12.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        final stats = [
          _CatalogStat(
            label: 'Total stock units',
            value: '$totalStock',
            icon: Icons.inventory_2_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          _CatalogStat(
            label: 'Products tracked',
            value: '${products.length}',
            icon: Icons.widgets_outlined,
            color: const Color(0xFF4266A7),
          ),
          _CatalogStat(
            label: 'Categories',
            value: '$categoryCount',
            icon: Icons.grid_view_rounded,
            color: const Color(0xFF247A8A),
          ),
          _CatalogStat(
            label: 'Low stock',
            value: '$lowStock',
            icon: Icons.warning_amber_rounded,
            color: const Color(0xFFB06B16),
          ),
          _CatalogStat(
            label: 'Out of stock',
            value: '$outOfStock',
            icon: Icons.remove_shopping_cart_outlined,
            color: const Color(0xFFB95037),
          ),
        ];
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final stat in stats) SizedBox(width: width, child: stat),
          ],
        );
      },
    );
  }

  Widget _inventoryRow(InventoryRecord product) {
    final color = product.stock == 0
        ? const Color(0xFFB95037)
        : product.stock <= 5
        ? const Color(0xFFB06B16)
        : const Color(0xFF0E796D);
    final status = product.stock == 0
        ? 'Out of stock'
        : product.stock <= 5
        ? 'Low stock'
        : 'Healthy';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ProductImage(
              image: product.image,
              width: 48,
              height: 48,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.model,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  product.category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '₱${product.price.toStringAsFixed(2)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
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
                '${product.stock} units',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: color,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 2),
          IconButton(
            tooltip: 'Edit stock',
            onPressed: () => _editStock(product),
            icon: const Icon(Icons.edit_outlined, size: 19),
          ),
        ],
      ),
    );
  }
}

class InventoryRecord {
  InventoryRecord({
    this.id,
    required this.model,
    required this.category,
    required this.image,
    required this.price,
    required this.stock,
  });
  final String? id;
  final String model;
  final String category;
  final String image;
  final double price;
  int stock;
}
