import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/sell_listing.dart';
import '../../models/stock_entry.dart';
import '../../services/grower_inventory_service.dart';
import '../../services/market_rates.dart';
import '../../widgets/sheet_widgets.dart';

/// Opens Post Listing: 1 product type → 2 lots → 3 kg per lot and price →
/// 4 terms → 5 review.
/// With [lotId] (Sell This Lot) it starts at step 3 with that lot chosen.
/// With [relist] (an expired listing) it starts at the review step with the
/// same lots, kg, price and terms, and fresh dates.
/// Returns the posted listing, or null if closed without posting.
Future<SellListing?> showPostListingSheet(
  BuildContext context, {
  String? lotId,
  SellListing? relist,
}) {
  return showRubberSheet<SellListing>(
    context,
    PostListingSheet(lotId: lotId, relist: relist),
  );
}

class PostListingSheet extends StatefulWidget {
  final String? lotId;
  final SellListing? relist;

  const PostListingSheet({super.key, this.lotId, this.relist});

  @override
  State<PostListingSheet> createState() => _PostListingSheetState();
}

class _PostListingSheetState extends State<PostListingSheet> {
  static const Color primaryGreen = Color(0xFF1F6B45);
  static const Color mutedText = Color(0xFF5D6A61);
  static const double epsilon = 0.000001;

  final inventory = GrowerInventoryService.instance;

  int step = 1;
  String? productType;
  bool fromLot = false;

  /// Set when an Edit link on the review step sent the grower back; the next
  /// valid step then returns straight to the review.
  bool reviewing = false;

  /// Ticked lots (stockId → kg box), in the order they were ticked.
  final Map<String, TextEditingController> picked = {};
  final priceController = TextEditingController();
  final locationController = TextEditingController();
  final notesController = TextEditingController();

  late ListingTerms terms;
  String period = '1w';

  /// The terms section that's open (one at a time), or null.
  String? openTerm = 'Availability';
  String? error;

  @override
  void initState() {
    super.initState();
    terms = ListingTerms.standard(DateTime.now());
    priceController.addListener(_refresh);

    final lot = widget.lotId == null
        ? null
        : inventory.stockById(widget.lotId!);
    if (lot != null) {
      fromLot = true;
      productType = lot.productType;
      step = 3;
      _pick(lot);
    }

    if (widget.relist != null) _startRelist(widget.relist!);
  }

  /// Fills the form from an expired listing: same lots (capped to what's
  /// free now), price and terms, with the same open period starting today.
  void _startRelist(SellListing old) {
    productType = old.productType;
    priceController.text = _plain(old.askingPrice);

    final parts = old.allocations.isNotEmpty
        ? {for (final a in old.allocations) a.stockId: a.quantity}
        : {if (old.stockId != null) old.stockId!: old.listedQuantity};
    for (final e in parts.entries) {
      final lot = inventory.stockById(e.key);
      if (lot == null) continue;
      final kg = e.value < _free(lot) ? e.value : _free(lot);
      if (kg > epsilon) _pick(lot, kg);
    }

    final oldTerms = old.terms;
    if (oldTerms != null) {
      final now = DateTime.now();
      final f = oldTerms.availableFrom;
      final u = oldTerms.availableUntil;
      final days = DateTime(
        u.year,
        u.month,
        u.day,
      ).difference(DateTime(f.year, f.month, f.day)).inDays;
      final from = DateTime(now.year, now.month, now.day, f.hour, f.minute);
      terms = oldTerms.copyWith(
        availableFrom: from.isBefore(now) ? now : from,
        availableUntil: DateTime(
          now.year,
          now.month,
          now.day + (days < 1 ? 1 : days),
          u.hour,
          u.minute,
        ),
      );
      period = switch (days) {
        3 => '3d',
        7 => '1w',
        14 => '2w',
        _ => 'custom',
      };
      locationController.text = oldTerms.location ?? '';
      notesController.text = oldTerms.notes ?? '';
    }

    if (picked.isEmpty) {
      step = 2;
      error = 'Those lots have no free stock now. Pick other lots.';
    } else {
      step = 5;
      reviewing = true;
    }
  }

  @override
  void dispose() {
    for (final c in picked.values) {
      c.dispose();
    }
    priceController.dispose();
    locationController.dispose();
    notesController.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  double _free(StockEntry lot) =>
      inventory.availableQuantityForStock(lot.stockId);

  String _plain(double kg) {
    final r = (kg * 10).round() / 10;
    return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(1);
  }

  void _pick(StockEntry lot, [double? kg]) {
    final c = TextEditingController(text: _plain(kg ?? _free(lot)));
    c.addListener(_refresh);
    picked[lot.stockId] = c;
  }

  void _unpick(String stockId) => picked.remove(stockId)?.dispose();

  void _clearPicked() {
    for (final id in picked.keys.toList()) {
      _unpick(id);
    }
  }

  /// Lots of the chosen product type with free kg, oldest first.
  List<StockEntry> get _productTypeLots =>
      inventory.stockEntries
          .where((s) => s.productType == productType && _free(s) > epsilon)
          .toList()
        ..sort((a, b) => a.productionDate.compareTo(b.productionDate));

  double get _total => picked.values.fold<double>(0, (t, c) {
    final q = double.tryParse(c.text.trim());
    return t + (q != null && q > 0 ? q : 0);
  });

  double? get _price => double.tryParse(priceController.text.trim());

  String _lots(int n) => '$n ${n == 1 ? 'lot' : 'lots'}';

  // ---------------------------------------------------------------------------
  // Step navigation

  void _back() => setState(() {
    error = null;
    step--;
  });

  void _next() {
    setState(() => error = null);

    switch (step) {
      case 1:
        if (productType == null) {
          return setState(() => error = 'Pick a product type.');
        }
        setState(() => step = 2);
      case 2:
        if (picked.isEmpty) {
          return setState(() => error = 'Tick at least one lot.');
        }
        setState(() => step = 3);
      case 3:
        final problem = _checkQuantities();
        if (problem != null) return setState(() => error = problem);
        setState(() => step = reviewing ? 5 : 4);
      case 4:
        setState(() => step = 5);
      default:
        _post();
    }
  }

  /// Edit link on the review step: jump to [target], come back after.
  void _editFromReview(int target) => setState(() {
    FocusScope.of(context).unfocus();
    error = null;
    reviewing = true;
    step = target;
  });

  String? _checkQuantities() {
    for (final entry in picked.entries) {
      final lot = inventory.stockById(entry.key)!;
      final q = double.tryParse(entry.value.text.trim());
      if (q == null || q < 0) return 'Enter kg for every lot.';
      if (q > _free(lot) + epsilon) {
        return '${lot.lotNumber} has only ${formatKg(_free(lot))}.';
      }
    }
    if (_total <= 0) return 'Enter how many kg to list.';
    final price = _price;
    if (price == null || price <= 0) return 'Enter a price per kg.';
    return null;
  }

  void _post() {
    final location = locationController.text.trim();
    final notes = notesController.text.trim();
    final finalTerms = terms.copyWith(
      location: () => location.isEmpty ? null : location,
      notes: () => notes.isEmpty ? null : notes,
    );

    final SellListing listing;
    try {
      listing = inventory.addLotListing(
        productType: productType!,
        quantities: {
          for (final e in picked.entries)
            e.key: double.tryParse(e.value.text.trim()) ?? 0,
        },
        price: _price ?? 0,
        terms: finalTerms,
      );
    } on StateError catch (e) {
      setState(() => error = e.message);
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, listing);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '${listing.displayId} posted · ${formatKg(listing.listedQuantity)}',
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Layout

  @override
  Widget build(BuildContext context) {
    final price = _price;

    return SheetLayout(
      title: step == 5 ? 'Review listing' : 'Post Listing',
      header: _buildProgress(),
      error: error,
      buttonLabel: step == 5
          ? 'Post Listing'
          : reviewing && step >= 3
          ? 'Back to review'
          : 'Next',
      onSave: _next,
      aboveButton: step == 3 || step == 4 ? _buildTotal(price) : null,
      children: switch (step) {
        1 => _buildProductTypeStep(),
        2 => _buildLotStep(),
        3 => _buildQuantityStep(price),
        4 => _buildTermsStep(),
        _ => _buildReviewStep(price),
      },
    );
  }

  Widget _buildProgress() {
    final details = step == 5
        ? 'Step 5 of 5 · check and post'
        : [
            'Step $step of 5',
            if (productType != null && step > 1) productType!,
            if (step > 2) _lots(picked.length),
          ].join(' · ');
    final canBack = step > 1 && !(fromLot && step == 3);

    return Column(
      children: [
        const SizedBox(height: 4),
        Row(
          children: [
            for (var i = 1; i <= 5; i++) ...[
              if (i > 1) const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= step ? primaryGreen : SheetStyle.chipBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text(
                details,
                style: const TextStyle(fontSize: 12, color: mutedText),
              ),
            ),
            if (canBack)
              TextButton(
                onPressed: _back,
                style: TextButton.styleFrom(
                  foregroundColor: primaryGreen,
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text(
                  '‹ Back',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _question(String text, [String? hint]) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint, style: const TextStyle(fontSize: 12, color: mutedText)),
          ],
        ],
      ),
    );
  }

  /// White option tile with a green outline when selected.
  Widget _option({
    required bool selected,
    required VoidCallback? onTap,
    required Widget child,
    double opacity = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Opacity(
        opacity: opacity,
        child: Material(
          color: selected ? const Color(0xFFF3FAF5) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: selected ? primaryGreen : Colors.white,
              width: 1.5,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Step 1: product type

  List<Widget> _buildProductTypeStep() {
    final byProductType = <String, double>{};
    for (final lot in inventory.stockEntries) {
      if (lot.remainingQuantity <= epsilon) continue;
      byProductType[lot.productType] =
          (byProductType[lot.productType] ?? 0) + _free(lot);
    }
    final productTypes = byProductType.keys.toList()..sort();

    return [
      _question('Which product type do you want to sell?'),
      if (productTypes.isEmpty)
        const Text(
          'No stock on hand. Add stock on My Stock first.',
          style: TextStyle(fontSize: 13, color: mutedText),
        ),
      for (final g in productTypes)
        _option(
          selected: productType == g,
          opacity: byProductType[g]! > epsilon ? 1 : 0.45,
          onTap: byProductType[g]! > epsilon
              ? () => setState(() {
                  if (productType != g) _clearPicked();
                  productType = g;
                  error = null;
                })
              : null,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  g,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                formatKg(byProductType[g]!),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: byProductType[g]! > epsilon ? primaryGreen : mutedText,
                ),
              ),
            ],
          ),
        ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Step 2: lots (one or more)

  List<Widget> _buildLotStep() {
    final lots = _productTypeLots;
    final pickedFree = lots
        .where((l) => picked.containsKey(l.stockId))
        .fold<double>(0, (t, l) => t + _free(l));

    return [
      _question('Which lots?', 'You can pick more than one. Oldest first.'),
      for (var i = 0; i < lots.length; i++)
        _option(
          selected: picked.containsKey(lots[i].stockId),
          onTap: () => setState(() {
            error = null;
            picked.containsKey(lots[i].stockId)
                ? _unpick(lots[i].stockId)
                : _pick(lots[i]);
          }),
          child: Row(
            children: [
              Icon(
                picked.containsKey(lots[i].stockId)
                    ? Icons.check_box
                    : Icons.check_box_outline_blank,
                color: picked.containsKey(lots[i].stockId)
                    ? primaryGreen
                    : const Color(0xFF9DB5A5),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  lots[i].lotNumber,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                formatKg(_free(lots[i])),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: primaryGreen,
                ),
              ),
            ],
          ),
        ),
      Row(
        children: [
          Expanded(
            child: Text(
              '${_lots(picked.length)} selected · ${formatKg(pickedFree)}',
              style: const TextStyle(fontSize: 12, color: mutedText),
            ),
          ),
          TextButton(
            onPressed: () => setState(() {
              for (final lot in lots) {
                if (!picked.containsKey(lot.stockId)) _pick(lot);
              }
            }),
            style: TextButton.styleFrom(foregroundColor: primaryGreen),
            child: const Text(
              'Select all',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Step 3: kg per lot and price

  List<Widget> _buildQuantityStep(double? price) {
    final entries = picked.entries.toList();

    return [
      _question('How much from each lot?', 'Type less to keep some in stock.'),
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            for (var i = 0; i < entries.length; i++)
              _quantityRow(
                entries[i].key,
                entries[i].value,
                i == entries.length - 1,
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      SheetTextField(
        label: 'Price for the whole listing (₹ per kg)',
        controller: priceController,
        hintText:
            MarketRates.rateFor(productType ?? '')?.round().toString() ?? '290',
        suffixText: '/kg',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Align(
          alignment: Alignment.centerRight,
          child: Text(
            MarketRates.compare(productType ?? '', price),
            style: const TextStyle(fontSize: 12, color: mutedText),
          ),
        ),
      ),
    ];
  }

  Widget _quantityRow(String stockId, TextEditingController c, bool last) {
    final lot = inventory.stockById(stockId)!;
    final free = _free(lot);
    final q = double.tryParse(c.text.trim());
    final bad = q == null || q < 0 || q > free + epsilon;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFE5EAE6))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              lot.lotNumber,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          Container(
            width: 96,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FBF9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: bad ? Colors.red.shade700 : const Color(0xFFC9D3CC),
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: c,
                    textAlign: TextAlign.right,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      semanticCounterText: 'kg from ${lot.lotNumber}',
                    ),
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                const SizedBox(width: 4),
                const Text(
                  'kg',
                  style: TextStyle(fontSize: 12, color: mutedText),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTotal(double? price) {
    final total = _total;
    final hasPrice = price != null && price > 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${_lots(picked.length)} · ${formatKg(total)}'
              '${hasPrice ? ' × ₹${price.round()}' : ''}',
              style: const TextStyle(fontSize: 12, color: mutedText),
            ),
          ),
          Text(
            hasPrice && total > 0 ? formatRupees(total * price) : '—',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Step 4: terms

  Future<void> _pickDate({required bool from}) async {
    final current = from ? terms.availableFrom : terms.availableUntil;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    final value = DateTime(
      picked.year,
      picked.month,
      picked.day,
      current.hour,
      current.minute,
    );
    setState(() {
      period = 'custom';
      terms = from
          ? terms.copyWith(availableFrom: value)
          : terms.copyWith(availableUntil: value);
    });
  }

  Future<void> _pickTime({required bool from}) async {
    final current = from ? terms.availableFrom : terms.availableUntil;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (picked == null) return;
    final value = DateTime(
      current.year,
      current.month,
      current.day,
      picked.hour,
      picked.minute,
    );
    setState(() {
      terms = from
          ? terms.copyWith(availableFrom: value)
          : terms.copyWith(availableUntil: value);
    });
  }

  void _setPeriod(String value) {
    const days = {'3d': 3, '1w': 7, '2w': 14};
    setState(() {
      period = value;
      final d = days[value];
      if (d != null) {
        final from = terms.availableFrom;
        final until = terms.availableUntil;
        terms = terms.copyWith(
          availableUntil: DateTime(
            from.year,
            from.month,
            from.day + d,
            until.hour,
            until.minute,
          ),
        );
      }
    });
  }

  /// Collapsible sections: one open at a time; closed ones show what's chosen.
  List<Widget> _buildTermsStep() {
    final t = terms;
    final location = locationController.text.trim();
    final notes = notesController.text.trim();
    String inOrder(List<String> options, Set<String> chosen) {
      final list = options.where(chosen.contains).toList();
      return list.isEmpty ? 'None picked' : list.join(', ');
    }

    final sections = <(String, IconData, String, List<Widget> Function())>[
      (
        'Availability',
        Icons.event_outlined,
        '${formatShortDate(t.availableFrom)} – '
            '${formatShortDate(t.availableUntil)}',
        _availabilityControls,
      ),
      (
        'Delivery',
        Icons.local_shipping_outlined,
        location.isEmpty ? t.delivery.label : '${t.delivery.label} · $location',
        _deliveryControls,
      ),
      (
        'Payment',
        Icons.payments_outlined,
        '${t.paymentTiming.label} · '
            '${inOrder(ListingTerms.paymentMethodOptions, t.paymentMethods)}',
        _paymentControls,
      ),
      (
        'Visibility',
        Icons.visibility_outlined,
        t.visibility.label,
        _visibilityControls,
      ),
      (
        'Contact',
        Icons.chat_bubble_outline,
        inOrder(ListingTerms.contactOptions, t.contactMethods),
        _contactControls,
      ),
      (
        'Notes',
        Icons.sticky_note_2_outlined,
        notes.isEmpty ? 'Add' : notes,
        _notesControls,
      ),
    ];

    return [
      _question('Listing terms'),
      for (final s in sections) _termSection(s.$1, s.$2, s.$3, s.$4),
    ];
  }

  Widget _termSection(
    String title,
    IconData icon,
    String summary,
    List<Widget> Function() controls,
  ) {
    final open = openTerm == title;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () => setState(() {
                FocusScope.of(context).unfocus();
                openTerm = open ? null : title;
              }),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
                child: Row(
                  children: [
                    Icon(icon, size: 20, color: primaryGreen),
                    const SizedBox(width: 10),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: open
                          ? const SizedBox.shrink()
                          : Text(
                              summary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: mutedText,
                              ),
                            ),
                    ),
                    Icon(
                      open ? Icons.expand_less : Icons.expand_more,
                      color: SheetStyle.hint,
                    ),
                  ],
                ),
              ),
            ),
            if (open)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                // Pale inset so the white fields and chips stand out.
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: SheetStyle.background,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: controls(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _availabilityControls() {
    const periodLabels = {
      '3d': '3 days',
      '1w': '1 week',
      '2w': '2 weeks',
      'custom': 'Custom',
    };

    Widget pair(Widget a, Widget b) => Row(
      children: [
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ],
    );

    return [
      SheetChoiceChips<String>(
        options: periodLabels.keys.toList(),
        selected: period,
        labelOf: (p) => periodLabels[p]!,
        onSelected: _setPeriod,
      ),
      const SizedBox(height: 12),
      pair(
        SheetTapField(
          label: 'Available from',
          value: formatDate(terms.availableFrom),
          icon: Icons.calendar_today_outlined,
          onTap: () => _pickDate(from: true),
        ),
        SheetTapField(
          label: 'Time',
          value: formatTime(terms.availableFrom),
          icon: Icons.schedule,
          onTap: () => _pickTime(from: true),
        ),
      ),
      const SizedBox(height: 10),
      pair(
        SheetTapField(
          label: 'Available until',
          value: formatDate(terms.availableUntil),
          icon: Icons.calendar_today_outlined,
          onTap: () => _pickDate(from: false),
        ),
        SheetTapField(
          label: 'Time',
          value: formatTime(terms.availableUntil),
          icon: Icons.schedule,
          onTap: () => _pickTime(from: false),
        ),
      ),
      const Padding(
        padding: EdgeInsets.only(top: 6),
        child: Text(
          'The listing closes on its own after this.',
          style: TextStyle(fontSize: 12, color: mutedText),
        ),
      ),
    ];
  }

  List<Widget> _deliveryControls() => [
    SheetChoiceChips<DeliveryOption>(
      options: DeliveryOption.values,
      selected: terms.delivery,
      labelOf: (d) => d.label,
      onSelected: (d) => setState(() => terms = terms.copyWith(delivery: d)),
    ),
    const SizedBox(height: 12),
    SheetTextField(
      label: terms.delivery == DeliveryOption.iDeliver
          ? 'Delivery area'
          : 'Pickup location',
      controller: locationController,
      hintText: 'Smoke house, Mohanpur',
      textCapitalization: TextCapitalization.sentences,
    ),
  ];

  List<Widget> _paymentControls() => [
    const Text(
      'When you get paid',
      style: TextStyle(fontSize: 12, color: mutedText),
    ),
    const SizedBox(height: 6),
    SheetChoiceChips<PaymentTiming>(
      options: PaymentTiming.values,
      selected: terms.paymentTiming,
      labelOf: (p) => p.label,
      onSelected: (p) =>
          setState(() => terms = terms.copyWith(paymentTiming: p)),
    ),
    const SizedBox(height: 12),
    const Text('How', style: TextStyle(fontSize: 12, color: mutedText)),
    const SizedBox(height: 6),
    SheetMultiChoiceChips<String>(
      options: ListingTerms.paymentMethodOptions,
      selected: terms.paymentMethods,
      labelOf: (m) => m,
      onChanged: (m) =>
          setState(() => terms = terms.copyWith(paymentMethods: m)),
    ),
  ];

  List<Widget> _visibilityControls() => [
    SheetChoiceChips<ListingVisibility>(
      options: ListingVisibility.values,
      selected: terms.visibility,
      labelOf: (v) => v.label,
      onSelected: (v) => setState(() => terms = terms.copyWith(visibility: v)),
    ),
  ];

  List<Widget> _contactControls() => [
    SheetMultiChoiceChips<String>(
      options: ListingTerms.contactOptions,
      selected: terms.contactMethods,
      labelOf: (c) => c,
      onChanged: (c) =>
          setState(() => terms = terms.copyWith(contactMethods: c)),
    ),
    const SizedBox(height: 4),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: terms.showPhone,
      activeThumbColor: Colors.white,
      activeTrackColor: primaryGreen,
      onChanged: (v) => setState(() => terms = terms.copyWith(showPhone: v)),
      title: const Text('Show my phone number', style: TextStyle(fontSize: 14)),
      subtitle: const Text(
        'Buyers can call you directly',
        style: TextStyle(fontSize: 12, color: mutedText),
      ),
    ),
  ];

  List<Widget> _notesControls() => [
    SheetTextField(
      label: 'Notes for buyers (optional)',
      controller: notesController,
      hintText: 'Well smoked, dry sheets. Loading help available.',
      minLines: 3,
      maxLines: 5,
      textCapitalization: TextCapitalization.sentences,
    ),
  ];

  // ---------------------------------------------------------------------------
  // Step 5: review

  List<Widget> _buildReviewStep(double? price) {
    final t = terms;
    final total = _total;
    final p = price ?? 0;
    final location = locationController.text.trim();
    final notes = notesController.text.trim();
    final lotsLine = picked.entries
        .map((e) {
          final lot = inventory.stockById(e.key)!;
          final q = double.tryParse(e.value.text.trim()) ?? 0;
          return '${lot.lotNumber} ${formatKg(q)}';
        })
        .join(' · ');
    String inOrder(List<String> options, Set<String> chosen) {
      final list = options.where(chosen.contains).toList();
      return list.isEmpty ? '—' : list.join(', ');
    }

    const bold = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
    const small = TextStyle(fontSize: 12, color: mutedText);

    Widget editLink(int target) => GestureDetector(
      onTap: () => _editFromReview(target),
      behavior: HitTestBehavior.opaque,
      child: const Padding(
        padding: EdgeInsets.only(left: 12, top: 2, bottom: 2),
        child: Text(
          'Edit',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: primaryGreen,
          ),
        ),
      ),
    );

    Widget card(List<Widget> children) => Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );

    Widget termRow(String label, String value, {bool first = false}) =>
        Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            border: first
                ? null
                : const Border(top: BorderSide(color: Color(0xFFEDF1EE))),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 84,
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 13, color: mutedText),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        );

    return [
      const SizedBox(height: 10),

      // What: product type, kg and lots.
      card([
        Row(
          children: [
            Expanded(
              child: Text('$productType · ${formatKg(total)}', style: bold),
            ),
            editLink(fromLot ? 3 : 2),
          ],
        ),
        const SizedBox(height: 3),
        Text(lotsLine, style: small),
      ]),

      // Price and value.
      card([
        Row(
          children: [
            Expanded(child: Text('₹${_plain(p)}/kg', style: bold)),
            Text(formatRupees(total * p), style: bold),
          ],
        ),
        const SizedBox(height: 3),
        Row(
          children: [
            Expanded(
              child: Text(
                MarketRates.compare(productType ?? '', price),
                style: small,
              ),
            ),
            editLink(3),
          ],
        ),
      ]),

      // Terms.
      card([
        Row(
          children: [
            const Expanded(child: Text('Terms', style: bold)),
            editLink(4),
          ],
        ),
        const SizedBox(height: 4),
        termRow(
          'Available',
          '${formatShortDate(t.availableFrom)} ${formatTime(t.availableFrom)}'
              ' – ${formatShortDate(t.availableUntil)} '
              '${formatTime(t.availableUntil)}',
          first: true,
        ),
        termRow(
          'Delivery',
          location.isEmpty
              ? t.delivery.label
              : '${t.delivery.label} · $location',
        ),
        termRow(
          'Payment',
          '${t.paymentTiming.label} · '
              '${inOrder(ListingTerms.paymentMethodOptions, t.paymentMethods)}',
        ),
        termRow('Visible to', t.visibility.label),
        termRow(
          'Contact',
          '${inOrder(ListingTerms.contactOptions, t.contactMethods)}'
              '${t.showPhone ? ' · number shown' : ''}',
        ),
        termRow('Notes', notes.isEmpty ? '—' : notes),
      ]),
    ];
  }
}
