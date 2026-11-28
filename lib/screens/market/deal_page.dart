import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/market.dart';
import '../../services/market_service.dart';
import '../../services/purchase_service.dart';
import '../../services/sales_service.dart';
import '../../widgets/sheet_widgets.dart';
import '../grower/purchase_slip_page.dart';
import '../grower/sale_slip_page.dart';
import 'market_sheets.dart';

/// One market deal, from offer to rating, from this phone's side.
class DealPage extends StatefulWidget {
  final String dealId;

  const DealPage({super.key, required this.dealId});

  @override
  State<DealPage> createState() => _DealPageState();
}

class _DealPageState extends State<DealPage> {
  static const green = Color(0xFF1F6B45);
  static const red = Color(0xFFB5473A);
  static const orange = Color(0xFFB87512);
  static const muted = Color(0xFF5D6A61);
  static const line = Color(0xFFE5EAE6);

  final market = MarketService.instance;

  void _run(void Function() action) {
    try {
      setState(action);
    } on StateError catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = market.dealById(widget.dealId);
    if (d == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Deal')),
        body: const Center(child: Text('This deal is gone.')),
      );
    }
    final turn = market.myTurn(d);
    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        backgroundColor: SheetStyle.background,
        title: Text('${d.productType} · ${d.number}'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _summary(d),
          const SizedBox(height: 10),
          _banner(d, turn),
          if (d.saleId != null || d.purchaseId != null) ...[
            const SizedBox(height: 10),
            _books(d),
          ],
          const SizedBox(height: 14),
          for (final m in d.messages) _message(d, m),
          const SizedBox(height: 8),
          ..._actions(d),
          if (d.canCancel) ...[
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                key: const Key('deal-cancel'),
                onPressed: () => _cancel(d),
                style: TextButton.styleFrom(foregroundColor: red),
                child: const Text('Cancel deal'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Pieces

  Widget _card({required Widget child, Color? color, Color? border}) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color ?? Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border ?? line),
        ),
        child: child,
      );

  Widget _kv(String k, String v, {Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(k, style: const TextStyle(fontSize: 13, color: muted)),
        ),
        Text(
          v,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    ),
  );

  Widget _summary(MarketDeal d) => _card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                d.otherShown,
                key: const Key('deal-other'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (d.otherVerified)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFE3EEE7),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Verified',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: green,
                  ),
                ),
              ),
          ],
        ),
        Text(
          [
            '${d.otherPlace} · ${d.otherKm.round()} km',
            if (d.otherTrust.isNotEmpty) d.otherTrust,
          ].join(' · '),
          style: const TextStyle(fontSize: 12, color: muted),
        ),
        const Divider(height: 20, color: Color(0xFFF0F3F1)),
        _kv('Weight', formatKg(d.finalKg)),
        _kv('Price', '${formatRupees(d.price)}/kg'),
        _kv(
          'Total',
          formatRupees(d.finalKg * d.price),
          color: d.isSelling ? green : red,
        ),
        _kv('Pickup', formatDate(d.pickupDate)),
        _kv('Payment', d.paymentTerms),
      ],
    ),
  );

  Widget _banner(MarketDeal d, String? turn) {
    final cancelled = d.status == DealStatus.cancelled;
    final c = cancelled
        ? red
        : turn != null
        ? orange
        : green;
    return Container(
      key: const Key('deal-status'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(
            cancelled
                ? Icons.block
                : turn != null
                ? Icons.touch_app_outlined
                : Icons.hourglass_empty,
            size: 18,
            color: c,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              turn ?? market.statusLine(d),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: c,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Links to the sale or purchase this deal made.
  Widget _books(MarketDeal d) {
    final sale = d.saleId == null
        ? null
        : SalesService.instance.sales
              .where((s) => s.id == d.saleId)
              .firstOrNull;
    final purchase = d.purchaseId == null
        ? null
        : PurchaseService.instance.purchases
              .where((p) => p.id == d.purchaseId)
              .firstOrNull;
    final label = sale != null
        ? '${sale.saleNumber} in Khata · ${formatKg(sale.kg)} off My Stock'
        : purchase != null
        ? '${purchase.purchaseNumber} in Khata'
              '${purchase.lotNumber == null ? '' : ' · ${purchase.lotNumber} in My Stock'}'
        : 'In Khata';
    return Material(
      color: const Color(0xFFF2F8F4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFCFE0D5)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final page = sale != null
              ? SaleSlipPage(saleId: sale.id)
              : purchase != null
              ? PurchaseSlipPage(purchaseId: purchase.id)
              : null;
          if (page == null) return;
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => page),
          );
          if (mounted) setState(() {});
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.check_circle, size: 18, color: green),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right, color: muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _message(MarketDeal d, DealMessage m) {
    final mine = m.fromMe;
    final offer = m.isOffer;
    final body = offer
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(m.text, style: const TextStyle(fontSize: 13, color: muted)),
              const SizedBox(height: 4),
              Text(
                '${formatRupees(m.price!)} × ${formatKg(m.kg ?? d.kg)}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                formatRupees(m.price! * (m.kg ?? d.kg)),
                style: const TextStyle(fontSize: 13, color: muted),
              ),
            ],
          )
        : Text(
            m.text,
            style: TextStyle(
              fontSize: 13,
              color: mine ? Colors.white : const Color(0xFF1D2420),
            ),
          );
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: offer
              ? Colors.white
              : mine
              ? green
              : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: offer
                ? orange
                : mine
                ? green
                : line,
            width: offer ? 1.5 : 1,
          ),
        ),
        child: body,
      ),
    );
  }

  Widget _button(
    String label,
    VoidCallback onTap, {
    bool primary = true,
    Key? key,
  }) => primary
      ? FilledButton(
          key: key,
          onPressed: onTap,
          style: FilledButton.styleFrom(
            backgroundColor: green,
            minimumSize: const Size(0, 48),
            shape: const StadiumBorder(),
          ),
          child: Text(label, textAlign: TextAlign.center),
        )
      : OutlinedButton(
          key: key,
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            foregroundColor: green,
            side: const BorderSide(color: Color(0xFFCFE0D5), width: 1.5),
            minimumSize: const Size(0, 48),
            shape: const StadiumBorder(),
          ),
          child: Text(label, textAlign: TextAlign.center),
        );

  Widget _pair(Widget a, Widget b) => Row(
    children: [
      Expanded(child: a),
      const SizedBox(width: 10),
      Expanded(child: b),
    ],
  );

  /// A step the other side does on their own phone; in this demo it's a
  /// button here.
  List<Widget> _demo(String label, VoidCallback onTap, String who) => [
    _button(label, onTap, primary: false, key: const Key('deal-demo')),
    Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        'Demo: in the real app the $who does this on their phone.',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, color: muted),
      ),
    ),
  ];

  // ---------------------------------------------------------------------------
  // What I can do now

  List<Widget> _actions(MarketDeal d) {
    final id = d.id;
    if (d.isSelling) {
      return switch (d.status) {
        DealStatus.offered => [
          _pair(
            _button('Counter', () => _counter(d), primary: false),
            _button(
              'Accept ${formatRupees(d.price)}',
              () => _run(() => market.acceptOffer(id)),
              key: const Key('deal-accept'),
            ),
          ),
          _note('Nothing is sold until you accept.'),
        ],
        DealStatus.agreed => [
          _button(
            'Confirm deal',
            () => _run(() => market.confirm(id)),
            key: const Key('deal-confirm'),
          ),
        ],
        DealStatus.confirmed when market.isNoShow(d) => [
          _card(
            color: const Color(0xFFFCEBEB),
            border: const Color(0xFFF0C8C2),
            child: Text(
              'The buyer didn’t come on ${formatShortDate(d.pickupDate)}. '
              'Give one more day, or cancel and the rubber goes back on sale.',
              style: const TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(height: 10),
          _button(
            'Give one more day',
            () => _run(() => market.oneMoreDay(id)),
            primary: false,
          ),
        ],
        DealStatus.confirmed => _demo(
          'Buyer has come to pick up',
          () => _run(() => market.buyerArrives(id)),
          'buyer',
        ),
        DealStatus.weighing => [
          _card(
            color: const Color(0xFFFFF8EE),
            border: const Color(0xFFF1DFC4),
            child: Text(
              'Buyer says ${formatKg(d.weighedKg!)} '
              '(${formatKg(d.kg - d.weighedKg!)} less · '
              '${(d.weighReason ?? '').toLowerCase()}). New total '
              '${formatRupees(d.weighedKg! * d.price)}, was '
              '${formatRupees(d.total)}.',
              style: const TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(height: 10),
          _pair(
            _button('Not right', () => _ownWeight(d), primary: false),
            _button(
              'Agree ${formatKg(d.weighedKg!)}',
              () => _run(() => market.agreeWeight(id)),
              key: const Key('deal-agree-weight'),
            ),
          ),
        ],
        DealStatus.pickedUp => _demo(
          'Buyer pays',
          () => _run(() => market.buyerPays(id)),
          'buyer',
        ),
        DealStatus.paidMarked => [
          _card(
            child: Text(
              'Buyer says paid ${formatRupees(d.paidAmount ?? 0)} by '
              '${d.paidMethod ?? 'UPI'}'
              '${d.paidRef == null ? '' : ' · ref ${d.paidRef}'}. '
              'Confirming adds it to your Cashbook today.',
              style: const TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(height: 10),
          _pair(
            _button(
              'Not received',
              () => _run(() => market.notReceived(id)),
              primary: false,
            ),
            _button(
              'Yes, got it',
              () => _run(() => market.gotPayment(id)),
              key: const Key('deal-got-paid'),
            ),
          ),
        ],
        DealStatus.paid => _rating(d, 'the buyer', MarketService.buyerTags),
        DealStatus.countered || DealStatus.cancelled => const [],
      };
    }
    return switch (d.status) {
      DealStatus.countered => [
        _pair(
          _button('Counter', () => _counterBack(d), primary: false),
          _button(
            'Accept ${formatRupees(d.price)}',
            () => _run(() => market.acceptCounter(id)),
            key: const Key('deal-accept'),
          ),
        ),
      ],
      DealStatus.confirmed => [
        _button(
          'Weigh at pickup',
          () => _weigh(d),
          key: const Key('deal-weigh'),
        ),
      ],
      DealStatus.pickedUp => [
        _button('Pay the grower', () => _pay(d), key: const Key('deal-pay')),
      ],
      DealStatus.paid => _rating(d, 'the rubber', MarketService.growerTags),
      _ => const [],
    };
  }

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 12, color: muted),
    ),
  );

  List<Widget> _rating(MarketDeal d, String who, List<String> tags) {
    if (d.myStars != null) {
      return [
        _card(
          child: Column(
            children: [
              Text(
                '★' * d.myStars! + '☆' * (5 - d.myStars!),
                style: const TextStyle(fontSize: 24, color: orange),
              ),
              if (d.myTags.isNotEmpty)
                Text(
                  d.myTags.join(' · '),
                  style: const TextStyle(fontSize: 12, color: muted),
                ),
            ],
          ),
        ),
      ];
    }
    return [
      _button('Rate $who', () async {
        final r = await showRateSheet(context, who: who, tags: tags);
        if (r != null) _run(() => market.rate(d.id, r.$1, r.$2));
      }, key: const Key('deal-rate')),
    ];
  }

  // ---------------------------------------------------------------------------
  // Sheets

  Future<void> _counter(MarketDeal d) async {
    final p = await showPriceSheet(
      context,
      title: 'Counter',
      subtitle:
          'They offer ${formatRupees(d.price)}/kg. You asked '
          '${formatRupees(d.askPrice)}.',
      initial: d.askPrice,
    );
    if (p != null) _run(() => market.counter(d.id, p));
  }

  Future<void> _counterBack(MarketDeal d) async {
    final p = await showPriceSheet(
      context,
      title: 'Counter',
      subtitle: 'The grower asks ${formatRupees(d.price)}/kg.',
      initial: (d.price - 1).roundToDouble(),
    );
    if (p != null) _run(() => market.counterBack(d.id, p));
  }

  Future<void> _ownWeight(MarketDeal d) async {
    final r = await showWeighSheet(
      context,
      agreedKg: d.kg,
      askReason: false,
      title: 'Your weight',
    );
    if (r != null) _run(() => market.ownWeight(d.id, r.$1));
  }

  Future<void> _weigh(MarketDeal d) async {
    final r = await showWeighSheet(context, agreedKg: d.kg, askReason: true);
    if (r != null) _run(() => market.weigh(d.id, r.$1, reason: r.$2));
  }

  Future<void> _pay(MarketDeal d) async {
    final p = PurchaseService.instance.purchases
        .where((x) => x.id == d.purchaseId)
        .firstOrNull;
    if (p == null) return;
    final r = await showPaySheet(context, owed: p.owed);
    if (r != null) _run(() => market.markPaid(d.id, r.$1, r.$2, ref: r.$3));
  }

  Future<void> _cancel(MarketDeal d) async {
    final late =
        d.status == DealStatus.confirmed &&
        !d.pickupDate.isAfter(DateTime.now().add(const Duration(days: 1)));
    final reason = await showCancelSheet(context, late: late);
    if (reason != null) _run(() => market.cancel(d.id, reason));
  }
}
