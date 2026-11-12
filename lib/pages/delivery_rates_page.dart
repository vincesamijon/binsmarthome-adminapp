import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../auth/login.dart';
import '../widgets/bouncy_card.dart';
import '../widgets/shared.dart';

enum DeliveryRateSort {
  municipalityAscending('Municipality A–Z'),
  municipalityDescending('Municipality Z–A'),
  feeAscending('Fee: lowest first'),
  feeDescending('Fee: highest first');

  const DeliveryRateSort(this.label);
  final String label;
}

List<Map<String, dynamic>> filterAndSortDeliveryRates(
  List<Map<String, dynamic>> rates, {
  String query = '',
  DeliveryRateSort sort = DeliveryRateSort.municipalityAscending,
}) {
  final normalizedQuery = query.trim().toLowerCase();
  final result = rates.where((rate) {
    final municipality = rate['municipality']?.toString().toLowerCase() ?? '';
    return municipality.contains(normalizedQuery);
  }).toList();
  result.sort((left, right) {
    final leftName = left['municipality'].toString().toLowerCase();
    final rightName = right['municipality'].toString().toLowerCase();
    final leftFee = double.tryParse(left['delivery_fee'].toString()) ?? 0;
    final rightFee = double.tryParse(right['delivery_fee'].toString()) ?? 0;
    return switch (sort) {
      DeliveryRateSort.municipalityAscending => leftName.compareTo(rightName),
      DeliveryRateSort.municipalityDescending => rightName.compareTo(leftName),
      DeliveryRateSort.feeAscending => leftFee.compareTo(rightFee),
      DeliveryRateSort.feeDescending => rightFee.compareTo(leftFee),
    };
  });
  return result;
}

String? validateDeliveryFee(String? value) {
  final text = value?.trim() ?? '';
  if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(text)) {
    return 'Enter a valid amount with no more than 2 decimal places.';
  }
  final amount = double.tryParse(text);
  if (amount == null || !amount.isFinite || amount < 0) {
    return 'Enter a non-negative delivery fee.';
  }
  return null;
}

String? validateDeliveryDiscountPercentage(String? value) {
  final text = value?.trim() ?? '';
  if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(text)) {
    return 'Enter a valid percentage with no more than 2 decimal places.';
  }
  final percentage = double.tryParse(text);
  if (percentage == null ||
      !percentage.isFinite ||
      percentage <= 0 ||
      percentage > 100) {
    return 'Enter a percentage greater than 0 and no more than 100.';
  }
  return null;
}

double calculatePercentageDeliveryFee(double baseFee, double percentageOff) {
  return (baseFee * (1 - percentageOff / 100) * 100).round() / 100;
}

String? validateDeliveryPromotionDuration(DateTime startsAt, DateTime endsAt) {
  if (!endsAt.isAfter(startsAt)) {
    return 'The end date and time must be after the start date and time.';
  }
  return null;
}

String deliveryFeeSaveErrorMessage(Object error) {
  if (error.toString().contains('PGRST116')) {
    return 'Supabase returned no updated row. Since this municipality is listed, '
        'check that the delivery_rates UPDATE policy allows this signed-in '
        'admin and that the trusted app_metadata.role claim is admin.';
  }
  return 'Unable to save delivery fee: $error';
}

class DeliveryPromotionDraft {
  const DeliveryPromotionDraft({
    required this.municipalities,
    required this.type,
    required this.value,
    required this.startsAt,
    required this.endsAt,
  });

  final List<String> municipalities;
  final String type;
  final double value;
  final DateTime startsAt;
  final DateTime endsAt;
}

class DeliveryRatesPage extends StatefulWidget {
  const DeliveryRatesPage({super.key, this.authClient});
  final SupabaseClient? authClient;

  @override
  State<DeliveryRatesPage> createState() => _DeliveryRatesPageState();
}

class _DeliveryRatesPageState extends State<DeliveryRatesPage> {
  List<Map<String, dynamic>> rates = [];
  List<Map<String, dynamic>> promotions = [];
  bool loading = true;
  String? loadError;
  String? promotionLoadError;
  String? savingMunicipality;
  bool savingPromotion = false;
  bool deletingAllPromotions = false;
  String? removingPromotionMunicipality;
  String searchQuery = '';
  DeliveryRateSort sort = DeliveryRateSort.municipalityAscending;

  SupabaseClient? get _client => widget.authClient;

  bool get _isAuthorized {
    final user = _client?.auth.currentUser;
    return hasAdminAccess(user?.id);
  }

  @override
  void initState() {
    super.initState();
    if (_isAuthorized) _loadRates();
  }

  Future<bool> _loadRates() async {
    final client = _client;
    if (client == null || !_isAuthorized) return false;
    setState(() {
      loading = true;
      loadError = null;
      promotionLoadError = null;
    });
    try {
      final rows = await client
          .from('delivery_rates')
          .select('municipality, delivery_fee')
          .order('municipality');
      List<Map<String, dynamic>> loadedPromotions = [];
      String? promotionsError;
      try {
        final promotionRows = await client
            .from('delivery_fee_promotions')
            .select(
              'municipality, promotion_type, promotion_fee, '
              'promotion_percentage, starts_at, ends_at',
            )
            .order('municipality');
        loadedPromotions = List<Map<String, dynamic>>.from(promotionRows);
      } catch (error) {
        promotionsError =
            'Unable to load shipping promotions: $error. '
            'Confirm the delivery promotions SQL migration has been applied.';
      }
      if (!mounted) return false;
      setState(() {
        rates = List<Map<String, dynamic>>.from(rows);
        promotions = loadedPromotions;
        promotionLoadError = promotionsError;
        loading = false;
      });
      return true;
    } catch (error) {
      if (!mounted) return false;
      setState(() {
        rates = [];
        promotions = [];
        loading = false;
        loadError = 'Unable to load delivery rates: $error';
      });
      return false;
    }
  }

  Future<void> _createPromotion() async {
    if (rates.isEmpty || savingPromotion) return;
    final draft = await showDialog<DeliveryPromotionDraft>(
      context: context,
      builder: (_) => DeliveryPromotionEditorDialog(
        municipalities: rates
            .map((rate) => rate['municipality'] as String)
            .toList(),
      ),
    );
    if (!mounted || draft == null) return;
    await _savePromotion(draft);
  }

  Future<void> _editPromotion(Map<String, dynamic> promotion) async {
    if (savingPromotion) return;
    final municipality = promotion['municipality'] as String;
    final draft = await showDialog<DeliveryPromotionDraft>(
      context: context,
      builder: (_) => DeliveryPromotionEditorDialog(
        municipalities: [municipality],
        initialPromotion: promotion,
      ),
    );
    if (!mounted || draft == null) return;
    await _savePromotion(draft);
  }

  Future<void> _savePromotion(DeliveryPromotionDraft draft) async {
    final client = _client;
    if (client == null || !_isAuthorized) {
      _showMessage('Your administrator access is no longer valid.');
      return;
    }
    if (draft.municipalities.isEmpty) {
      _showMessage('Select at least one municipality for this promotion.');
      return;
    }
    if (draft.type == 'percentage' && (draft.value <= 0 || draft.value > 100)) {
      _showMessage('Enter a discount percentage greater than 0 and up to 100.');
      return;
    }
    final durationError = validateDeliveryPromotionDuration(
      draft.startsAt,
      draft.endsAt,
    );
    if (durationError != null) {
      _showMessage(durationError);
      return;
    }

    setState(() => savingPromotion = true);
    try {
      await client
          .from('delivery_fee_promotions')
          .upsert(
            draft.municipalities
                .map(
                  (municipality) => {
                    'municipality': municipality,
                    'promotion_type': draft.type,
                    'promotion_fee': draft.type == 'fixed' ? draft.value : 0,
                    'promotion_percentage': draft.type == 'percentage'
                        ? draft.value
                        : null,
                    'starts_at': draft.startsAt.toUtc().toIso8601String(),
                    'ends_at': draft.endsAt.toUtc().toIso8601String(),
                  },
                )
                .toList(),
            onConflict: 'municipality',
          );
      final refreshed = await _loadRates();
      if (!mounted) return;
      _showMessage(
        refreshed
            ? 'Shipping promotion saved for ${draft.municipalities.length} '
                  '${draft.municipalities.length == 1 ? 'municipality' : 'municipalities'}.'
            : 'Promotion saved, but the refreshed rates could not be loaded. '
                  '${loadError ?? ''}',
      );
    } catch (error) {
      if (mounted) _showMessage('Unable to save shipping promotion: $error');
    } finally {
      if (mounted) setState(() => savingPromotion = false);
    }
  }

  Future<void> _removePromotion(String municipality) async {
    final client = _client;
    if (client == null || !_isAuthorized) {
      _showMessage('Your administrator access is no longer valid.');
      return;
    }
    setState(() => removingPromotionMunicipality = municipality);
    try {
      await client
          .from('delivery_fee_promotions')
          .delete()
          .eq('municipality', municipality);
      final refreshed = await _loadRates();
      if (!mounted) return;
      _showMessage(
        refreshed
            ? 'Shipping promotion removed for $municipality.'
            : 'Promotion removed, but the refreshed rates could not be loaded. '
                  '${loadError ?? ''}',
      );
    } catch (error) {
      if (mounted) _showMessage('Unable to remove shipping promotion: $error');
    } finally {
      if (mounted) setState(() => removingPromotionMunicipality = null);
    }
  }

  Future<void> _removeAllPromotions() async {
    final client = _client;
    if (client == null || !_isAuthorized) {
      _showMessage('Your administrator access is no longer valid.');
      return;
    }
    if (promotions.isEmpty || deletingAllPromotions) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete all shipping promotions?'),
        content: Text(
          'This permanently removes all ${promotions.length} saved '
          'promotions, including scheduled and expired promotions. '
          'Municipality base fees will remain unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete all'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final expectedCount = promotions.length;
    setState(() => deletingAllPromotions = true);
    try {
      final deletedRows = await client
          .from('delivery_fee_promotions')
          .delete()
          .not('municipality', 'is', null)
          .select('municipality');
      if (deletedRows.length != expectedCount) {
        throw StateError(
          'Expected to delete $expectedCount shipping promotions, '
          'but Supabase confirmed ${deletedRows.length}. Check the '
          'delivery_fee_promotions DELETE row-level security policy.',
        );
      }
      final refreshed = await _loadRates();
      if (!mounted) return;
      _showMessage(
        refreshed
            ? 'All shipping promotions were deleted.'
            : 'Promotions deleted, but the refreshed rates could not be loaded. '
                  '${loadError ?? ''}',
      );
    } catch (error) {
      if (mounted)
        _showMessage('Unable to delete all shipping promotions: $error');
    } finally {
      if (mounted) setState(() => deletingAllPromotions = false);
    }
  }

  Future<void> _editRate(Map<String, dynamic> rate) async {
    final municipality = rate['municipality'] as String;
    final fee = await showDialog<double>(
      context: context,
      builder: (_) => DeliveryFeeEditorDialog(
        municipality: municipality,
        initialFee: _feeValue(rate['delivery_fee']),
      ),
    );
    if (!mounted || fee == null) return;
    await _saveRate(municipality, fee);
  }

  Future<void> _saveRate(String municipality, double fee) async {
    final client = _client;
    if (client == null || !_isAuthorized) {
      _showMessage('Your administrator access is no longer valid.');
      return;
    }
    setState(() => savingMunicipality = municipality);
    try {
      final updated = await client
          .from('delivery_rates')
          .update({'delivery_fee': fee})
          .eq('municipality', municipality)
          .select('municipality, delivery_fee')
          .maybeSingle();
      if (updated == null) {
        throw StateError(
          'No row was updated. Confirm this municipality exists and your admin role is active.',
        );
      }
      final refreshed = await _loadRates();
      if (!mounted) return;
      _showMessage(
        refreshed
            ? 'Delivery fee for $municipality saved.'
            : 'Fee saved, but the refreshed rates could not be loaded. ${loadError ?? ''}',
      );
    } catch (error) {
      if (mounted) _showMessage(deliveryFeeSaveErrorMessage(error));
    } finally {
      if (mounted) setState(() => savingMunicipality = null);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final titleMessage = _client == null
        ? 'Sign in as an authorized administrator to manage delivery fees.'
        : !_isAuthorized
        ? 'This account is not authorized for the admin workspace.'
        : null;
    final visibleRates = filterAndSortDeliveryRates(
      rates,
      query: searchQuery,
      sort: sort,
    );
    return PageFrame(
      title: 'Bohol delivery fees',
      subtitle:
          'Manage delivery charges across Bohol. Updates apply to future orders.',
      child: titleMessage != null
          ? _RatesMessage(message: titleMessage)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.location_city_outlined,
                      size: 19,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Municipalities',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${rates.length} total',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _DeliveryPromotionsPanel(
                  promotions: promotions,
                  loadError: promotionLoadError,
                  saving: savingPromotion,
                  deletingAll: deletingAllPromotions,
                  removingMunicipality: removingPromotionMunicipality,
                  onCreate: rates.isEmpty || promotionLoadError != null
                      ? null
                      : _createPromotion,
                  onRetry: _loadRates,
                  onEdit: _editPromotion,
                  onRemove: _removePromotion,
                  onRemoveAll: _removeAllPromotions,
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final searchField = TextField(
                      onChanged: (value) => setState(() => searchQuery = value),
                      decoration: InputDecoration(
                        hintText: 'Search municipality',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: searchQuery.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () =>
                                    setState(() => searchQuery = ''),
                                icon: const Icon(Icons.close_rounded),
                              ),
                        filled: true,
                        fillColor: Theme.of(context).colorScheme.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                      ),
                    );
                    return Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 8),
                        PopupMenuButton<DeliveryRateSort>(
                          tooltip: 'Sort by ${sort.label}',
                          initialValue: sort,
                          onSelected: (value) => setState(() => sort = value),
                          itemBuilder: (context) => DeliveryRateSort.values
                              .map(
                                (value) => PopupMenuItem<DeliveryRateSort>(
                                  value: value,
                                  child: Row(
                                    children: [
                                      Expanded(child: Text(value.label)),
                                      if (value == sort)
                                        Icon(
                                          Icons.check_rounded,
                                          size: 18,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.primary,
                                        ),
                                    ],
                                  ),
                                ),
                              )
                              .toList(),
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Theme.of(
                                  context,
                                ).colorScheme.outlineVariant,
                              ),
                            ),
                            child: Icon(
                              Icons.sort_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      '${visibleRates.length} of ${rates.length} municipalities',
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    if (searchQuery.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(() => searchQuery = ''),
                        child: const Text('Clear search'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (loading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (loadError != null)
                  _RatesMessage(
                    message: loadError!,
                    action: TextButton.icon(
                      onPressed: _loadRates,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Try again'),
                    ),
                  )
                else if (rates.isEmpty)
                  const _RatesMessage(
                    message: 'No delivery rates were found in Supabase.',
                  )
                else if (visibleRates.isEmpty)
                  const _RatesMessage(
                    message:
                        'No municipalities match your search. Try another name.',
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = switch (constraints.maxWidth) {
                        >= 1100 => 6,
                        >= 820 => 4,
                        >= 560 => 3,
                        >= 400 => 2,
                        _ => 1,
                      };
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: visibleRates.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          mainAxisExtent: 68,
                        ),
                        itemBuilder: (context, index) {
                          final rate = visibleRates[index];
                          final municipality = rate['municipality'] as String;
                          final promotion = promotions
                              .where(
                                (item) => item['municipality'] == municipality,
                              )
                              .firstOrNull;
                          return _RateCard(
                            key: ValueKey(municipality),
                            municipality: municipality,
                            fee: rate['delivery_fee'],
                            promotion: promotion,
                            index: index,
                            saving: savingMunicipality == municipality,
                            onEdit: () => _editRate(rate),
                          );
                        },
                      );
                    },
                  ),
              ],
            ),
    );
  }
}

class DeliveryPromotionEditorDialog extends StatefulWidget {
  const DeliveryPromotionEditorDialog({
    required this.municipalities,
    this.initialPromotion,
    super.key,
  });

  final List<String> municipalities;
  final Map<String, dynamic>? initialPromotion;

  @override
  State<DeliveryPromotionEditorDialog> createState() =>
      _DeliveryPromotionEditorDialogState();
}

class _DeliveryPromotionEditorDialogState
    extends State<DeliveryPromotionEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _discountController;
  late final Set<String> _selectedMunicipalities;
  late DateTime _startsAt;
  late DateTime _endsAt;
  String _promotionType = 'free';

  @override
  void initState() {
    super.initState();
    final promotion = widget.initialPromotion;
    final initialType = promotion?['promotion_type']?.toString();
    _discountController = TextEditingController(
      text: switch (initialType) {
        'percentage' => _formatPercentage(
          _numericFee(promotion?['promotion_percentage']) ?? 0,
        ),
        'fixed' => _feeValue(promotion?['promotion_fee']),
        _ => '',
      },
    );
    _selectedMunicipalities = promotion == null
        ? {}
        : {promotion['municipality'].toString()};
    final now = DateTime.now();
    final localNow = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    );
    _startsAt =
        DateTime.tryParse(
          promotion?['starts_at']?.toString() ?? '',
        )?.toLocal() ??
        localNow;
    _endsAt =
        DateTime.tryParse(promotion?['ends_at']?.toString() ?? '')?.toLocal() ??
        localNow.add(const Duration(days: 7));
    _promotionType = initialType == 'fixed' || initialType == 'percentage'
        ? initialType!
        : 'free';
  }

  @override
  void dispose() {
    _discountController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime({required bool start}) async {
    final current = start ? _startsAt : _endsAt;
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (!mounted || time == null) return;
    setState(() {
      final selected = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      if (start) {
        _startsAt = selected;
      } else {
        _endsAt = selected;
      }
    });
  }

  String _formatDateTime(BuildContext context, DateTime value) {
    final localizations = MaterialLocalizations.of(context);
    return '${localizations.formatMediumDate(value)} '
        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(value))}';
  }

  @override
  Widget build(BuildContext context) {
    final allSelected =
        widget.municipalities.isNotEmpty &&
        _selectedMunicipalities.length == widget.municipalities.length;
    final durationError = validateDeliveryPromotionDuration(_startsAt, _endsAt);
    return AlertDialog(
      title: Text(
        widget.initialPromotion == null
            ? 'Shipping promotion'
            : 'Edit shipping promotion',
      ),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Promotion type',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      avatar: const Icon(Icons.card_giftcard_rounded),
                      label: const Text('Free shipping'),
                      selected: _promotionType == 'free',
                      onSelected: (_) =>
                          setState(() => _promotionType = 'free'),
                    ),
                    ChoiceChip(
                      avatar: const Icon(Icons.local_offer_outlined),
                      label: const Text('Percentage discount'),
                      selected: _promotionType == 'percentage',
                      onSelected: (_) =>
                          setState(() => _promotionType = 'percentage'),
                    ),
                    if (widget.initialPromotion?['promotion_type'] == 'fixed')
                      ChoiceChip(
                        avatar: const Icon(Icons.payments_outlined),
                        label: const Text('Existing fixed fee'),
                        selected: _promotionType == 'fixed',
                        onSelected: (_) =>
                            setState(() => _promotionType = 'fixed'),
                      ),
                  ],
                ),
                if (_promotionType != 'free') ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _discountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Shipping discount',
                      prefixText: _promotionType == 'fixed' ? '₱ ' : null,
                      suffixText: _promotionType == 'percentage'
                          ? '% off'
                          : null,
                      helperText: _promotionType == 'fixed'
                          ? 'Legacy fixed fee; new discounts use a percentage.'
                          : 'Reduce each selected municipality’s base fee by this percentage.',
                    ),
                    validator: _promotionType == 'fixed'
                        ? validateDeliveryFee
                        : validateDeliveryDiscountPercentage,
                  ),
                ],
                const SizedBox(height: 16),
                if (widget.initialPromotion != null) ...[
                  Text(
                    'Municipality: ${widget.municipalities.single}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ] else ...[
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Municipalities',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text('${_selectedMunicipalities.length} selected'),
                    ],
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Select all municipalities'),
                    value: allSelected,
                    onChanged: (selected) {
                      setState(() {
                        _selectedMunicipalities
                          ..clear()
                          ..addAll(
                            selected == true ? widget.municipalities : const [],
                          );
                      });
                    },
                  ),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 180),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final municipality in widget.municipalities)
                          CheckboxListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                            ),
                            title: Text(municipality),
                            value: _selectedMunicipalities.contains(
                              municipality,
                            ),
                            onChanged: (selected) {
                              setState(() {
                                if (selected == true) {
                                  _selectedMunicipalities.add(municipality);
                                } else {
                                  _selectedMunicipalities.remove(municipality);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => _pickDateTime(start: true),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text('Starts: ${_formatDateTime(context, _startsAt)}'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _pickDateTime(start: false),
                  icon: const Icon(Icons.stop_rounded),
                  label: Text('Ends: ${_formatDateTime(context, _endsAt)}'),
                ),
                if (durationError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    durationError,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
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
            if (!_formKey.currentState!.validate()) return;
            if (_selectedMunicipalities.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Select at least one municipality.'),
                ),
              );
              return;
            }
            if (durationError != null) return;
            Navigator.pop(
              context,
              DeliveryPromotionDraft(
                municipalities: _selectedMunicipalities.toList()..sort(),
                type: _promotionType,
                value: _promotionType == 'free'
                    ? 0
                    : double.parse(_discountController.text.trim()),
                startsAt: _startsAt,
                endsAt: _endsAt,
              ),
            );
          },
          child: Text(
            widget.initialPromotion == null ? 'Save promotion' : 'Save changes',
          ),
        ),
      ],
    );
  }
}

class _DeliveryPromotionsPanel extends StatefulWidget {
  const _DeliveryPromotionsPanel({
    required this.promotions,
    required this.loadError,
    required this.saving,
    required this.deletingAll,
    required this.removingMunicipality,
    required this.onCreate,
    required this.onRetry,
    required this.onEdit,
    required this.onRemove,
    required this.onRemoveAll,
  });

  final List<Map<String, dynamic>> promotions;
  final String? loadError;
  final bool saving;
  final bool deletingAll;
  final String? removingMunicipality;
  final VoidCallback? onCreate;
  final VoidCallback onRetry;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final ValueChanged<String> onRemove;
  final VoidCallback onRemoveAll;

  @override
  State<_DeliveryPromotionsPanel> createState() =>
      _DeliveryPromotionsPanelState();
}

class _DeliveryPromotionsPanelState extends State<_DeliveryPromotionsPanel> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final now = DateTime.now().toUtc();
    final currentOrUpcoming = widget.promotions.where((promotion) {
      final endsAt = DateTime.tryParse(promotion['ends_at'].toString());
      return endsAt != null && endsAt.isAfter(now);
    }).length;
    return BouncyCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.local_offer_outlined, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _expanded = !_expanded),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Free and discounted shipping',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    Text(
                                      '${widget.promotions.length} saved · '
                                      '$currentOrUpcoming active or scheduled',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                _expanded
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                color: colors.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: widget.saving ? null : widget.onCreate,
                    icon: widget.saving
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add_rounded),
                    label: const Text('Create promotion'),
                  ),
                ),
              ],
            ),
            if (widget.loadError != null && _expanded) ...[
              const Divider(height: 20),
              Text(widget.loadError!),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: widget.onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry loading promotions'),
                ),
              ),
            ],
            if (_expanded && widget.promotions.isNotEmpty) ...[
              const Divider(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed:
                      widget.deletingAll ||
                          widget.saving ||
                          widget.removingMunicipality != null
                      ? null
                      : widget.onRemoveAll,
                  icon: widget.deletingAll
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.delete_sweep_outlined),
                  label: Text(
                    widget.deletingAll
                        ? 'Deleting...'
                        : 'Delete all promotions',
                  ),
                ),
              ),
              for (final promotion in widget.promotions)
                _DeliveryPromotionRow(
                  promotion: promotion,
                  removing:
                      widget.removingMunicipality == promotion['municipality'],
                  disabled:
                      widget.deletingAll ||
                      widget.saving ||
                      widget.removingMunicipality != null,
                  onEdit: () => widget.onEdit(promotion),
                  onRemove: () =>
                      widget.onRemove(promotion['municipality'].toString()),
                ),
            ],
            if (_expanded &&
                widget.promotions.isEmpty &&
                widget.loadError == null) ...[
              const Divider(height: 20),
              const Text('No saved shipping promotions.'),
            ],
          ],
        ),
      ),
    );
  }
}

class _DeliveryPromotionRow extends StatelessWidget {
  const _DeliveryPromotionRow({
    required this.promotion,
    required this.removing,
    required this.disabled,
    required this.onEdit,
    required this.onRemove,
  });

  final Map<String, dynamic> promotion;
  final bool removing;
  final bool disabled;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  String _dateTime(BuildContext context, DateTime value) {
    final localizations = MaterialLocalizations.of(context);
    return '${localizations.formatMediumDate(value.toLocal())} '
        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(value.toLocal()))}';
  }

  @override
  Widget build(BuildContext context) {
    final start = DateTime.tryParse(promotion['starts_at'].toString());
    final end = DateTime.tryParse(promotion['ends_at'].toString());
    final now = DateTime.now().toUtc();
    final active =
        start != null &&
        end != null &&
        !now.isBefore(start.toUtc()) &&
        now.isBefore(end.toUtc());
    final scheduled = start != null && now.isBefore(start.toUtc());
    final status = active
        ? 'Active'
        : scheduled
        ? 'Scheduled'
        : 'Expired';
    final promotionType = promotion['promotion_type']?.toString() ?? 'fixed';
    final percentage = _numericFee(promotion['promotion_percentage']);
    final promotionLabel = switch (promotionType) {
      'free' => 'Free shipping',
      'percentage' when percentage != null =>
        '${_formatPercentage(percentage)}% off',
      _ => '₱${_feeValue(promotion['promotion_fee'])} shipping',
    };
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        promotionType == 'free'
            ? Icons.card_giftcard_rounded
            : Icons.local_offer_outlined,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: Text(
        '${promotion['municipality']} · $status · $promotionLabel',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        start == null || end == null
            ? 'Invalid promotion schedule'
            : '${_dateTime(context, start)} – ${_dateTime(context, end)}',
      ),
      trailing: removing
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Edit promotion for ${promotion['municipality']}',
                  onPressed: disabled ? null : onEdit,
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: 'Remove promotion for ${promotion['municipality']}',
                  onPressed: disabled ? null : onRemove,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
    );
  }
}

class DeliveryFeeEditorDialog extends StatefulWidget {
  const DeliveryFeeEditorDialog({
    required this.municipality,
    required this.initialFee,
  });

  final String municipality;
  final String initialFee;

  @override
  State<DeliveryFeeEditorDialog> createState() =>
      _DeliveryFeeEditorDialogState();
}

class _DeliveryFeeEditorDialogState extends State<DeliveryFeeEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialFee);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Edit fee: ${widget.municipality}'),
    content: Form(
      key: _formKey,
      child: TextFormField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'Delivery fee',
          prefixText: '₱ ',
          helperText: 'Use a non-negative amount with up to 2 decimals.',
        ),
        validator: validateDeliveryFee,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.pop(context, double.parse(_controller.text.trim()));
        },
        child: const Text('Save fee'),
      ),
    ],
  );
}

String _feeValue(dynamic fee) {
  final amount = _numericFee(fee);
  return amount?.toStringAsFixed(2) ?? '';
}

double? _numericFee(dynamic fee) {
  if (fee == null) return null;
  final amount = double.tryParse(fee.toString());
  if (amount == null || !amount.isFinite) return null;
  return amount;
}

String _formatFee(dynamic fee) {
  final amount = _numericFee(fee);
  return amount?.toStringAsFixed(2) ?? '';
}

String _formatPercentage(double percentage) {
  return percentage == percentage.truncateToDouble()
      ? percentage.toStringAsFixed(0)
      : percentage.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}

double? _promotionFeeForRate(Map<String, dynamic> promotion, double? baseFee) {
  final type = promotion['promotion_type']?.toString() ?? 'fixed';
  return switch (type) {
    'free' => 0,
    'percentage' =>
      baseFee == null
          ? null
          : calculatePercentageDeliveryFee(
              baseFee,
              _numericFee(promotion['promotion_percentage']) ?? 0,
            ),
    _ => _numericFee(promotion['promotion_fee']),
  };
}

class _RateCard extends StatelessWidget {
  const _RateCard({
    super.key,
    required this.municipality,
    required this.fee,
    required this.promotion,
    required this.saving,
    required this.onEdit,
    required this.index,
  });

  final String municipality;
  final dynamic fee;
  final Map<String, dynamic>? promotion;
  final bool saving;
  final VoidCallback onEdit;
  final int index;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final promotionFee = promotion == null
        ? null
        : _promotionFeeForRate(promotion!, _numericFee(fee));
    final promotionStartsAt = promotion == null
        ? null
        : DateTime.tryParse(promotion!['starts_at'].toString());
    final promotionEndsAt = promotion == null
        ? null
        : DateTime.tryParse(promotion!['ends_at'].toString());
    final now = DateTime.now().toUtc();
    final promotionActive =
        promotion != null &&
        promotionStartsAt != null &&
        promotionEndsAt != null &&
        !now.isBefore(promotionStartsAt.toUtc()) &&
        now.isBefore(promotionEndsAt.toUtc()) &&
        promotionFee != null &&
        promotionFee < (_numericFee(fee) ?? 0);
    final promotionScheduled =
        promotion != null &&
        promotionStartsAt != null &&
        promotionEndsAt != null &&
        now.isBefore(promotionStartsAt.toUtc()) &&
        now.isBefore(promotionEndsAt.toUtc());
    final displayFee = promotionActive ? promotionFee : _numericFee(fee);
    final accents = [
      colors.primaryContainer,
      const Color(0xFFE7F4EF),
      const Color(0xFFFFF1DB),
      const Color(0xFFF0EAFE),
    ];
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: saving ? null : onEdit,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accents[index % accents.length],
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.location_on_rounded,
                  size: 18,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      municipality,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${promotionActive ? 'Promo ₱${_formatFee(displayFee)} · base ' : ''}'
                      '₱${_feeValue(fee)}'
                      '${promotionScheduled ? ' · Scheduled' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: promotionActive
                            ? colors.tertiary
                            : colors.primary,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 2),
              if (saving)
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: Padding(
                    padding: EdgeInsets.all(7),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                IconButton(
                  tooltip: 'Edit $municipality fee',
                  onPressed: onEdit,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 30,
                    height: 30,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.edit_rounded,
                    size: 16,
                    color: colors.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RatesMessage extends StatelessWidget {
  const _RatesMessage({required this.message, this.action});
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => BouncyCard(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          if (action != null) ...[const SizedBox(height: 8), action!],
        ],
      ),
    ),
  );
}
