import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../services/grower_inventory_service.dart';
import '../../services/market_service.dart';
import '../../widgets/sheet_widgets.dart';

double? _num(TextEditingController c) =>
    double.tryParse(c.text.trim().replaceAll(',', ''));

String _plain(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

/// A form sheet that runs [onSave], showing any StateError it throws.
/// [onSave] returns the value to close with.
class _FormSheet<T> extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String buttonLabel;
  final List<Widget> Function(void Function(VoidCallback) setState) fields;
  final T Function() onSave;
  final Widget? aboveButton;

  const _FormSheet({
    super.key,
    required this.title,
    this.subtitle,
    required this.buttonLabel,
    required this.fields,
    required this.onSave,
    this.aboveButton,
  });

  @override
  State<_FormSheet<T>> createState() => _FormSheetState<T>();
}

class _FormSheetState<T> extends State<_FormSheet<T>> {
  String? error;

  void _save() {
    try {
      final v = widget.onSave();
      Navigator.pop(context, v);
    } on StateError catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => SheetLayout(
    title: widget.title,
    subtitle: widget.subtitle,
    error: error,
    buttonLabel: widget.buttonLabel,
    onSave: _save,
    aboveButton: widget.aboveButton,
    children: widget.fields(setState),
  );
}

/// Asks for a price per kg. Returns it, or null when closed.
Future<double?> showPriceSheet(
  BuildContext context, {
  required String title,
  required String subtitle,
  required double initial,
  String buttonLabel = 'Send',
}) {
  final c = TextEditingController(text: _plain(initial));
  return showRubberSheet<double>(
    context,
    _FormSheet<double>(
      key: const Key('price-sheet'),
      title: title,
      subtitle: subtitle,
      buttonLabel: buttonLabel,
      fields: (_) => [
        SheetTextField(
          key: const Key('price-field'),
          label: 'Price per kg',
          controller: c,
          suffixText: '₹/kg',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
        ),
      ],
      onSave: () {
        final v = _num(c);
        if (v == null || v <= 0) throw StateError('Enter the price per kg.');
        return v;
      },
    ),
  );
}

/// Weight at pickup. Asks why when it's less than [agreedKg].
/// Returns (kg, reason).
Future<(double, String?)?> showWeighSheet(
  BuildContext context, {
  required double agreedKg,
  required bool askReason,
  String title = 'Weigh at pickup',
}) {
  final kg = TextEditingController(text: _plain(agreedKg));
  String? reason;
  return showRubberSheet<(double, String?)>(
    context,
    _FormSheet<(double, String?)>(
      key: const Key('weigh-sheet'),
      title: title,
      subtitle: 'Agreed ${formatKg(agreedKg)}. Enter what the scale shows.',
      buttonLabel: 'Save weight',
      fields: (setState) => [
        SheetTextField(
          key: const Key('weigh-kg'),
          label: 'Weighed',
          controller: kg,
          suffixText: 'kg',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
        ),
        if (askReason) ...[
          const SheetSection('If less, why?'),
          SheetChoiceChips<String>(
            options: MarketService.weighReasons,
            selected: reason,
            labelOf: (r) => r,
            pill: true,
            onSelected: (r) => setState(() => reason = r),
          ),
        ],
      ],
      onSave: () {
        final v = _num(kg);
        if (v == null || v <= 0) throw StateError('Enter the weight.');
        if (v > agreedKg + 0.001) {
          throw StateError('Enter up to the ${formatKg(agreedKg)} agreed.');
        }
        if (askReason && v < agreedKg - 0.001 && reason == null) {
          throw StateError('Pick why the weight is less.');
        }
        return (v, reason);
      },
    ),
  );
}

/// Buyer pays: amount, Cash or UPI, optional UPI ref. (Buying side, kept
/// for the dealer app.)
Future<(double, String, String)?> showPaySheet(
  BuildContext context, {
  required double owed,
}) {
  final amount = TextEditingController(text: _plain(owed.roundToDouble()));
  final ref = TextEditingController();
  var method = 'UPI';
  return showRubberSheet<(double, String, String)>(
    context,
    _FormSheet<(double, String, String)>(
      key: const Key('pay-sheet'),
      title: 'Pay',
      subtitle: '${formatRupees(owed)} to pay',
      buttonLabel: 'Mark paid',
      fields: (setState) => [
        SheetTextField(
          key: const Key('pay-amount'),
          label: 'Amount',
          controller: amount,
          suffixText: '₹',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SheetSection('How'),
        SheetChoiceChips<String>(
          options: MarketService.payMethods,
          selected: method,
          labelOf: (m) => m,
          pill: true,
          onSelected: (m) => setState(() => method = m),
        ),
        if (method == 'UPI') ...[
          const SizedBox(height: 10),
          SheetTextField(
            label: 'UPI ref (optional)',
            controller: ref,
            keyboardType: TextInputType.number,
          ),
        ],
      ],
      onSave: () {
        final v = _num(amount);
        if (v == null || v <= 0) throw StateError('Enter the amount.');
        if (v > owed + 0.5) {
          throw StateError('That is more than the ${formatRupees(owed)} due.');
        }
        return (v, method, method == 'UPI' ? ref.text : '');
      },
    ),
  );
}

/// Stars and quick tags for the other side.
Future<(int, List<String>)?> showRateSheet(
  BuildContext context, {
  required String who,
  required List<String> tags,
}) {
  var stars = 5;
  final picked = <String>{};
  return showRubberSheet<(int, List<String>)>(
    context,
    _FormSheet<(int, List<String>)>(
      key: const Key('rate-sheet'),
      title: 'How was $who?',
      subtitle: 'Shown to others as a short trust line.',
      buttonLabel: 'Done',
      fields: (setState) => [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                key: Key('star-$i'),
                tooltip: '$i star${i == 1 ? '' : 's'}',
                onPressed: () => setState(() => stars = i),
                icon: Icon(
                  i <= stars ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 36,
                  color: const Color(0xFFB87512),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        SheetMultiChoiceChips<String>(
          options: tags,
          selected: picked,
          labelOf: (t) => t,
          onChanged: (s) => setState(() {
            picked
              ..clear()
              ..addAll(s);
          }),
        ),
      ],
      onSave: () => (stars, picked.toList()),
    ),
  );
}

/// Why the deal is cancelled.
Future<String?> showCancelSheet(BuildContext context, {required bool late}) {
  String? reason;
  return showRubberSheet<String>(
    context,
    _FormSheet<String>(
      key: const Key('cancel-sheet'),
      title: 'Cancel deal?',
      subtitle: late
          ? 'Less than a day before pickup: it shows as a late cancel.'
          : 'The other side is told straight away.',
      buttonLabel: 'Cancel deal',
      fields: (setState) => [
        const SheetSection('Reason'),
        SheetChoiceChips<String>(
          options: MarketService.cancelReasons,
          selected: reason,
          labelOf: (r) => r,
          pill: true,
          onSelected: (r) => setState(() => reason = r),
        ),
      ],
      onSave: () {
        if (reason == null) throw StateError('Pick a reason.');
        return reason!;
      },
    ),
  );
}

/// Grower offers stock for a buyer's wanted post: lot, kg, price.
Future<String?> showOfferStockSheet(BuildContext context, String wantedId) {
  final market = MarketService.instance;
  final inv = GrowerInventoryService.instance;
  final w = MarketService.sampleWanted.firstWhere((x) => x.id == wantedId);
  final lots = inv.stockEntries
      .where(
        (s) =>
            s.productType == w.productType &&
            inv.availableQuantityForStock(s.stockId) > 0.5,
      )
      .toList();
  var lot = lots.isEmpty ? null : lots.first;
  double free(String id) => inv.availableQuantityForStock(id);
  final kg = TextEditingController(
    text: lot == null
        ? ''
        : _plain(free(lot.stockId) < w.kg ? free(lot.stockId) : w.kg),
  );
  final price = TextEditingController(text: _plain(market.wantedMaxPrice(w)));
  return showRubberSheet<String>(
    context,
    _FormSheet<String>(
      key: const Key('offer-stock-sheet'),
      title: 'Offer my stock',
      subtitle:
          '${MarketService.buyers[w.buyer].alias} wants ${formatKg(w.kg)} '
          '${w.productType}, up to ${formatRupees(market.wantedMaxPrice(w))}/kg',
      buttonLabel: 'Send offer',
      fields: (setState) => [
        const SheetSection('From lot'),
        SheetChoiceChips<String>(
          options: [for (final s in lots) s.stockId],
          selected: lot?.stockId,
          labelOf: (id) {
            final s = lots.firstWhere((x) => x.stockId == id);
            return '${s.lotNumber} · ${formatKg(free(id))} free';
          },
          pill: true,
          onSelected: (id) =>
              setState(() => lot = lots.firstWhere((x) => x.stockId == id)),
        ),
        const SizedBox(height: 10),
        SheetTextField(
          key: const Key('offer-stock-kg'),
          label: 'How much',
          controller: kg,
          suffixText: 'kg',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 10),
        SheetTextField(
          key: const Key('offer-stock-price'),
          label: 'Your price per kg',
          controller: price,
          suffixText: '₹/kg',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
      ],
      onSave: () {
        final l = lot;
        if (l == null) {
          throw StateError('No ${w.productType} free in My Stock.');
        }
        return market
            .offerToWanted(
              wantedId,
              stockId: l.stockId,
              kg: _num(kg) ?? 0,
              price: _num(price) ?? 0,
            )
            .id;
      },
    ),
  );
}
