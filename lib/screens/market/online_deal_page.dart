import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../services/market_service.dart';
import '../../services/online_deals.dart';
import '../../services/online_listings.dart';
import '../../widgets/sheet_widgets.dart';
import 'market_sheets.dart';

const _green = Color(0xFF1F6B45);
const _red = Color(0xFFB5473A);
const _orange = Color(0xFFB87512);
const _muted = Color(0xFF5D6A61);
const _line = Color(0xFFE5EAE6);

String _plain(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

double? _num(TextEditingController c) =>
    double.tryParse(c.text.replaceAll(',', '').trim());

/// A dealer's offer on a real listing: price, kg (part is fine), pickup
/// day. Sends it and returns the new deal's id.
Future<String?> showOnlineOfferSheet(BuildContext context, OnlineListing l) =>
    showRubberSheet<String>(context, _OfferSheet(listing: l));

class _OfferSheet extends StatefulWidget {
  final OnlineListing listing;

  const _OfferSheet({required this.listing});

  @override
  State<_OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends State<_OfferSheet> {
  late final price = TextEditingController(text: _plain(widget.listing.price));
  late final kg = TextEditingController(text: _plain(widget.listing.kg));
  var pickup = DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 1));
  String? error;
  bool busy = false;

  @override
  void dispose() {
    price.dispose();
    kg.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final id = await OnlineDeals.current.makeOffer(
        widget.listing,
        price: _num(price) ?? 0,
        kg: _num(kg) ?? 0,
        pickup: pickup,
      );
      if (mounted) Navigator.pop(context, id);
    } on StateError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.listing;
    return SheetLayout(
      key: const Key('online-offer-sheet'),
      title: 'Make offer',
      subtitle:
          '${l.productType} · ${formatKg(l.kg)} · asking '
          '${formatRupees(l.price)}/kg',
      error: error,
      buttonLabel: busy ? 'Sending…' : 'Send offer',
      onSave: busy ? null : _send,
      aboveButton: ListenableBuilder(
        listenable: Listenable.merge([price, kg]),
        builder: (_, _) => _total((_num(price) ?? 0) * (_num(kg) ?? 0)),
      ),
      children: [
        SheetTextField(
          key: const Key('offer-price'),
          label: 'Your price per kg',
          controller: price,
          suffixText: '₹/kg',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 10),
        SheetTextField(
          key: const Key('offer-kg'),
          label: 'How much (up to ${formatKg(l.kg)})',
          controller: kg,
          suffixText: 'kg',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 10),
        SheetTapField(
          label: 'Pickup day',
          value: formatDate(pickup),
          icon: Icons.event_outlined,
          onTap: () async {
            final today = DateUtils.dateOnly(DateTime.now());
            final d = await showDatePicker(
              context: context,
              initialDate: pickup,
              firstDate: today,
              lastDate: today.add(const Duration(days: 30)),
            );
            if (d != null) setState(() => pickup = d);
          },
        ),
        const SizedBox(height: 8),
        const Text(
          'The seller answers on their phone. Your name shows only once the '
          'deal is made.',
          style: TextStyle(fontSize: 12, color: _muted),
        ),
      ],
    );
  }

  Widget _total(double amount) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: const Color(0xFFF2F8F4),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFCFE0D5)),
    ),
    child: Row(
      children: [
        const Expanded(
          child: Text(
            'You’ll pay',
            style: TextStyle(fontSize: 13, color: SheetStyle.labelColor),
          ),
        ),
        Text(
          formatRupees(amount),
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: SheetStyle.primary,
          ),
        ),
      ],
    ),
  );
}

/// A list of my online deals, for the market pages.
class OnlineDealList extends StatelessWidget {
  final List<OnlineDeal> deals;
  final void Function(OnlineDeal) onTap;

  const OnlineDealList({super.key, required this.deals, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final online = OnlineDeals.current;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          for (var i = 0; i < deals.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: Color(0xFFF0F3F1)),
            () {
              final d = deals[i];
              final turn = online.myTurn(d);
              return InkWell(
                key: Key('online-deal-${d.id}'),
                onTap: () => onTap(d),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${online.otherName(d)} · ${d.productType} · '
                              '${formatKg(d.kg)}',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              turn ?? online.statusLine(d),
                              style: TextStyle(
                                fontSize: 12,
                                color: d.status == OnlineDealStatus.cancelled
                                    ? _red
                                    : turn != null
                                    ? _orange
                                    : _muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${formatRupees(d.price)}/kg',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }(),
          ],
        ],
      ),
    );
  }
}

/// One online deal, either side: the terms, the back-and-forth, and what
/// I can do now. Updates live as the other side answers.
class OnlineDealPage extends StatefulWidget {
  final String dealId;

  const OnlineDealPage({super.key, required this.dealId});

  @override
  State<OnlineDealPage> createState() => _OnlineDealPageState();
}

class _OnlineDealPageState extends State<OnlineDealPage> {
  final online = OnlineDeals.current;
  bool busy = false;

  void _snack(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _run(Future<void> Function() move, String done) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await move();
      if (mounted) _snack(done);
    } on StateError catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _counter(OnlineDeal d) async {
    final seller = online.amSeller(d);
    final p = await showPriceSheet(
      context,
      title: seller ? 'Ask for more' : 'Offer less',
      subtitle: seller
          ? 'They offer ${formatRupees(d.price)}/kg.'
          : 'They ask ${formatRupees(d.price)}/kg.',
      initial: seller ? d.price + 2 : d.price - 2,
    );
    if (p == null || !mounted) return;
    await _run(() => online.counter(d.id, p), 'Sent');
  }

  Future<void> _cancel(OnlineDeal d) async {
    final reason = await showCancelSheet(context, late: false);
    if (reason == null || !mounted) return;
    await _run(() => online.cancel(d.id, reason), 'Deal cancelled');
  }

  Future<void> _weigh(OnlineDeal d) async {
    final r = await showWeighSheet(context, agreedKg: d.kg, askReason: true);
    if (r == null || !mounted) return;
    await _run(
      () => online.weigh(d.id, r.$1, reason: r.$2),
      'Sent · they check the weight',
    );
  }

  Future<void> _ownWeight(OnlineDeal d) async {
    final r = await showWeighSheet(
      context,
      agreedKg: d.kg,
      askReason: false,
      title: 'Your weight',
    );
    if (r == null || !mounted) return;
    await _run(
      () => online.agreeWeight(d.id, ownKg: r.$1),
      'Picked up · added to Khata',
    );
  }

  Future<void> _pay(OnlineDeal d) async {
    final r = await showPaySheet(context, owed: d.total);
    if (r == null || !mounted) return;
    final (amount, method, ref) = r;
    if (amount < d.total - 1) {
      _snack('Pay the whole ${formatRupees(d.total)} here.');
      return;
    }
    await _run(
      () => online.markPaid(d.id, method, ref: ref),
      'Sent · they confirm they got it',
    );
  }

  Future<void> _rate(OnlineDeal d) async {
    final seller = online.amSeller(d);
    final r = await showRateSheet(
      context,
      who: online.otherName(d),
      tags: seller ? MarketService.buyerTags : MarketService.growerTags,
    );
    if (r == null || !mounted) return;
    await _run(() => online.rate(d.id, r.$1, r.$2), 'Thanks for rating');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: online,
    builder: (context, _) {
      final d = online.byId(widget.dealId);
      return Scaffold(
        backgroundColor: SheetStyle.background,
        appBar: AppBar(
          title: Text(d == null ? 'Deal' : '${d.productType} · ${d.number}'),
          backgroundColor: SheetStyle.background,
        ),
        body: d == null
            ? const Center(
                child: Text('Loading…', style: TextStyle(color: _muted)),
              )
            : _body(d),
        bottomNavigationBar: d == null ? null : _actions(d),
      );
    },
  );

  Widget _body(OnlineDeal d) {
    final seller = online.amSeller(d);
    final phone = online.otherPhone(d);
    final turn = online.myTurn(d);
    final rate = MarketService.rateOf(d.productType);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        // Where it stands.
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: d.status == OnlineDealStatus.cancelled
                ? const Color(0xFFF8E9E6)
                : d.isMade
                ? const Color(0xFFE3F1E8)
                : turn != null
                ? const Color(0xFFF5EDE1)
                : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _line),
          ),
          child: Text(
            turn ?? online.statusLine(d),
            key: const Key('online-deal-status'),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: d.status == OnlineDealStatus.cancelled
                  ? _red
                  : turn != null
                  ? _orange
                  : _green,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    formatRupees(d.price),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: _green,
                    ),
                  ),
                  const Text(
                    ' /kg',
                    style: TextStyle(fontSize: 13, color: _muted),
                  ),
                  const Spacer(),
                  Text(
                    formatKg(d.kg),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Text(
                'Total ${formatRupees(d.total)} · asked '
                '${formatRupees(d.askPrice)} · market ${formatRupees(rate)}',
                style: const TextStyle(fontSize: 13, color: _muted),
              ),
              const Divider(height: 22, color: Color(0xFFF0F3F1)),
              _kv(seller ? 'Buyer' : 'Seller', online.otherName(d)),
              if (phone != null) _kv('Phone', phone),
              _kv(
                'Place',
                seller
                    ? '${d.buyerPlace[3]}, ${d.buyerPlace[2]}'
                    : '${d.sellerPlace[3]}, ${d.sellerPlace[2]}',
              ),
              _kv('Pickup', formatDate(d.pickup)),
              if (d.payment.isNotEmpty) _kv('Payment', d.payment),
              if (d.weighedKg != null)
                _kv(
                  'Weighed',
                  '${formatKg(d.weighedKg!)}'
                      '${(d.weighReason ?? '').isEmpty ? '' : ' · ${d.weighReason}'}',
                ),
              if (d.paidAmount != null &&
                  d.status.index >= OnlineDealStatus.paidMarked.index)
                _kv(
                  'Paid',
                  '${formatRupees(d.paidAmount!)} · ${d.paidMethod ?? ''}'
                      '${(d.paidRef ?? '').isEmpty ? '' : ' · ${d.paidRef}'}',
                ),
              if ((seller ? d.ratingByBuyer : d.ratingBySeller) case final r?)
                _kv('They rated you', '${'★' * r.stars}${'☆' * (5 - r.stars)}'),
            ],
          ),
        ),
        if (d.isPickedUp) _khataLine(d, seller),
        if (!d.isMade && d.status != OnlineDealStatus.cancelled)
          const Padding(
            padding: EdgeInsets.fromLTRB(2, 8, 2, 0),
            child: Text(
              'Names and numbers show once the deal is made.',
              style: TextStyle(fontSize: 12, color: _muted),
            ),
          ),
        if (d.status == OnlineDealStatus.confirmed)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
            child: Text(
              seller
                  ? 'The buyer weighs at pickup; you check the weight. Then '
                        'it goes in your Khata.'
                  : 'Weigh at pickup. Once they agree the weight, it goes in '
                        'your Khata and My Stock.',
              style: const TextStyle(fontSize: 12, color: _muted),
            ),
          ),
        const SizedBox(height: 14),
        const Text(
          'Messages',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        for (final m in d.messages) _bubble(m, mine: m.bySeller == seller),
      ],
    );
  }

  /// In my Khata (or why not yet).
  Widget _khataLine(OnlineDeal d, bool seller) {
    final problem = online.bookingProblems[d.id];
    final booked = online.bookedAs(d.id) != null;
    final text =
        problem ??
        (booked
            ? seller
                  ? 'In your Khata sales${d.status == OnlineDealStatus.paid ? ' · paid' : ''}.'
                  : 'In your Khata purchases and My Stock'
                        '${d.status == OnlineDealStatus.paid ? ' · paid' : ''}.'
            : 'Adding to your Khata…');
    return Container(
      key: const Key('online-deal-khata'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: problem != null ? const Color(0xFFF8E9E6) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _line),
      ),
      child: Row(
        children: [
          Icon(
            problem != null ? Icons.error_outline : Icons.menu_book_outlined,
            size: 18,
            color: problem != null ? _red : _green,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: problem != null ? _red : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bubble(OnlineDealMessage m, {required bool mine}) => Align(
    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 290),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: mine ? const Color(0xFFE3F1E8) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: mine ? const Color(0xFFCFE0D5) : _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (m.isOffer)
            Text(
              '${formatRupees(m.price!)}/kg',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: _green,
              ),
            ),
          Text(m.text, style: const TextStyle(fontSize: 14)),
          const SizedBox(height: 2),
          Text(
            '${formatShortDate(m.at)} '
            '${m.at.hour.toString().padLeft(2, '0')}:'
            '${m.at.minute.toString().padLeft(2, '0')}',
            style: const TextStyle(fontSize: 10, color: _muted),
          ),
        ],
      ),
    ),
  );

  /// The buttons for my turn, and Cancel while the deal is open.
  Widget? _actions(OnlineDeal d) {
    final seller = online.amSeller(d);
    final buttons = <Widget>[];
    switch (d.status) {
      case OnlineDealStatus.offered when seller:
        buttons.addAll([
          _button('Ask more', 'deal-online-counter', () => _counter(d)),
          _button(
            'Accept ${formatRupees(d.price)}',
            'deal-online-accept',
            () => _run(() => online.accept(d.id), 'Deal made'),
            filled: true,
          ),
        ]);
      case OnlineDealStatus.countered when !seller:
        buttons.addAll([
          _button('Offer less', 'deal-online-counter', () => _counter(d)),
          _button(
            'Accept ${formatRupees(d.price)}',
            'deal-online-accept',
            () => _run(() => online.accept(d.id), 'Sent · they confirm last'),
            filled: true,
          ),
        ]);
      case OnlineDealStatus.agreed when seller:
        buttons.add(
          _button(
            'Confirm deal',
            'deal-online-accept',
            () => _run(() => online.accept(d.id), 'Deal made'),
            filled: true,
          ),
        );
      case OnlineDealStatus.confirmed when !seller:
        buttons.add(
          _button(
            'Weigh at pickup',
            'deal-online-weigh',
            () => _weigh(d),
            filled: true,
          ),
        );
      case OnlineDealStatus.confirmed when seller && online.isNoShow(d):
        buttons.add(
          _button(
            'Give one more day',
            'deal-online-more-day',
            () => _run(() => online.oneMoreDay(d.id), 'Pickup moved'),
          ),
        );
      case OnlineDealStatus.weighing when seller:
        buttons.addAll([
          _button('My weight', 'deal-online-own-weight', () => _ownWeight(d)),
          _button(
            'Agree ${formatKg(d.finalKg)}',
            'deal-online-agree-weight',
            () => _run(
              () => online.agreeWeight(d.id),
              'Picked up · added to Khata',
            ),
            filled: true,
          ),
        ]);
      case OnlineDealStatus.pickedUp when !seller:
        buttons.add(
          _button(
            'Pay ${formatRupees(d.total)}',
            'deal-online-pay',
            () => _pay(d),
            filled: true,
          ),
        );
      case OnlineDealStatus.paidMarked when seller:
        buttons.addAll([
          _button(
            'Not received',
            'deal-online-not-received',
            () => _run(() => online.notReceived(d.id), 'Sent'),
          ),
          _button(
            'Got it',
            'deal-online-got-paid',
            () =>
                _run(() => online.gotPayment(d.id), 'Paid · in your cashbook'),
            filled: true,
          ),
        ]);
      case OnlineDealStatus.paid when online.myTurn(d) != null:
        buttons.add(
          _button(
            'Rate the deal',
            'deal-online-rate',
            () => _rate(d),
            filled: true,
          ),
        );
      default:
    }
    final canCancel = d.canCancel;
    if (buttons.isEmpty && !canCancel) return null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (buttons.isNotEmpty)
              Row(
                children: [
                  for (var i = 0; i < buttons.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: buttons[i]),
                  ],
                ],
              ),
            if (canCancel)
              TextButton(
                key: const Key('deal-online-cancel'),
                onPressed: busy ? null : () => _cancel(d),
                style: TextButton.styleFrom(foregroundColor: _red),
                child: const Text('Cancel deal'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _button(
    String label,
    String key,
    VoidCallback onTap, {
    bool filled = false,
  }) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      backgroundColor: filled ? const WidgetStatePropertyAll(_green) : null,
    );
    return filled
        ? FilledButton(
            key: Key(key),
            onPressed: busy ? null : onTap,
            style: style,
            child: Text(label),
          )
        : OutlinedButton(
            key: Key(key),
            onPressed: busy ? null : onTap,
            style: style,
            child: Text(label),
          );
  }

  Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(k, style: const TextStyle(fontSize: 13, color: _muted)),
        ),
        Flexible(
          child: Text(
            v,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
