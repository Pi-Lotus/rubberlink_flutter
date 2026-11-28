import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/market.dart';
import '../../services/market_service.dart';
import '../../widgets/sheet_widgets.dart';
import '../grower/post_listing_sheet.dart';
import 'deal_page.dart';
import 'market_sheets.dart';

const _green = Color(0xFF1F6B45);
const _red = Color(0xFFB5473A);
const _orange = Color(0xFFB87512);
const _purple = Color(0xFF7A4FA3);
const _muted = Color(0xFF5D6A61);
const _line = Color(0xFFE5EAE6);

/// The market: selling (my listings, offers, buyers' wanted posts) and
/// buying (listings near me, my deals, my wanted posts). An on-phone demo:
/// sample buyers and growers answer straight away.
class MarketPage extends StatefulWidget {
  const MarketPage({super.key});

  @override
  State<MarketPage> createState() => _MarketPageState();
}

class _MarketPageState extends State<MarketPage> {
  final market = MarketService.instance;
  String? grade; // buying: grade filter, null = all

  @override
  void initState() {
    super.initState();
    market.receiveSampleOffers();
  }

  Future<void> _push(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    final n = market.receiveSampleOffers();
    setState(() {});
    if (n > 0) _snack(n == 1 ? 'A buyer sent an offer' : '$n new offers');
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final selling = market.side == MarketSide.selling;
    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Market'),
        backgroundColor: SheetStyle.background,
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('market-fab'),
        onPressed: selling ? _postListing : _postWanted,
        backgroundColor: _green,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.add),
        label: Text(
          selling ? 'Post listing' : 'Post what you want',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          SheetSegment<MarketSide>(
            key: const Key('market-side'),
            options: MarketSide.values,
            selected: market.side,
            labelOf: (s) =>
                s == MarketSide.selling ? 'I’m selling' : 'I’m buying',
            onSelected: (s) => setState(() => market.side = s),
          ),
          const SizedBox(height: 6),
          const Text(
            'Demo market: sample buyers and growers answer at once. '
            'Deals still go into your Khata and My Stock.',
            style: TextStyle(fontSize: 12, color: _muted),
          ),
          const SizedBox(height: 12),
          ...(selling ? _selling() : _buying()),
        ],
      ),
    );
  }

  Future<void> _postListing() async {
    final l = await showPostListingSheet(context);
    if (!mounted || l == null) return;
    final n = market.receiveSampleOffers();
    setState(() {});
    _snack(
      '${l.displayId} is in the market'
      '${n > 0 ? ' · a buyer already sent an offer' : ''}',
    );
  }

  Future<void> _postWanted() async {
    final ok = await showWantedSheet(context);
    if (!mounted || ok != true) return;
    setState(() {});
    _snack('Posted · growers are answering');
  }

  // ---------------------------------------------------------------------------
  // Selling

  List<Widget> _selling() {
    final deals = market.dealsFor(MarketSide.selling);
    final open =
        deals.where((d) => d.isOpen || market.myTurn(d) != null).toList()
          ..sort((a, b) {
            final ta = market.myTurn(a) != null ? 0 : 1;
            final tb = market.myTurn(b) != null ? 0 : 1;
            return ta != tb ? ta - tb : b.createdAt.compareTo(a.createdAt);
          });
    final done = deals.where((d) => !open.contains(d)).toList();
    final listings = market.myListings
        .where((l) => market.openDealForListing(l.listingId) == null)
        .toList();
    return [
      _heading('Offers and deals'),
      if (open.isEmpty)
        _note('No offers yet. Post a listing and buyers will send offers.')
      else
        _list([for (final d in open) _dealRow(d)]),
      _heading('Your listings in the market'),
      if (listings.isEmpty)
        _note('No listings waiting for offers.')
      else
        _list([
          for (final l in listings)
            () {
              final (rank, of) = market.rankOf(l);
              return _row(
                title:
                    '${l.displayId} · ${l.productType} · ${formatKg(l.listedQuantity)}',
                sub:
                    '$rank${_th(rank)} of $of nearby · ${market.viewsOf(l)} views · '
                    '${market.callsOf(l)} calls',
                trailing: '${formatRupees(l.askingPrice)}/kg',
              );
            }(),
        ]),
      _heading('Buyers want'),
      for (final w in MarketService.sampleWanted) _wantedCard(w),
      if (done.isNotEmpty) ...[
        _heading('Finished'),
        _list([for (final d in done) _dealRow(d)]),
      ],
    ];
  }

  static String _th(int n) => n == 1
      ? 'st'
      : n == 2
      ? 'nd'
      : n == 3
      ? 'rd'
      : 'th';

  Widget _wantedCard(SampleWanted w) {
    final b = MarketService.buyers[w.buyer];
    final have = market.availableKg(w.productType);
    final max = market.wantedMaxPrice(w);
    final until = DateUtils.dateOnly(DateTime.now())
        .add(Duration(days: w.daysLeft));
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _purple.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${w.productType} · ${formatKg(w.kg)}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _tag('Wanted', _purple, const Color(0xFFEFE8F6)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Up to ${formatRupees(max)}/kg · by ${formatShortDate(until)} · '
            '${b.alias} · ${b.km.round()} km',
            style: const TextStyle(fontSize: 12, color: _muted),
          ),
          Text(b.trust, style: const TextStyle(fontSize: 12, color: _muted)),
          const SizedBox(height: 8),
          Text(
            have > 0.5
                ? 'You have ${formatKg(have)} ${w.productType} free'
                : 'No ${w.productType} free in My Stock',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: have > 0.5 ? _green : _muted,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: Key('offer-stock-${w.id}'),
              onPressed: have > 0.5 ? () => _offerStock(w) : null,
              style: FilledButton.styleFrom(
                backgroundColor: _green,
                shape: const StadiumBorder(),
              ),
              child: const Text('Offer my stock'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _offerStock(SampleWanted w) async {
    final id = await showOfferStockSheet(context, w.id);
    if (!mounted || id == null) return;
    await _push(DealPage(dealId: id));
  }

  // ---------------------------------------------------------------------------
  // Buying

  List<Widget> _buying() {
    final deals = market.dealsFor(MarketSide.buying);
    final open = deals
        .where((d) => d.isOpen || market.myTurn(d) != null)
        .toList();
    final done = deals.where((d) => !open.contains(d)).toList();
    final grades = {for (final l in MarketService.sampleListings) l.productType}
        .toList();
    final listings = market.availableListings(productType: grade);
    final wanted = market.myWanted.where((w) => !w.closed).toList();
    return [
      if (open.isNotEmpty) ...[
        _heading('Your deals'),
        _list([for (final d in open) _dealRow(d)]),
      ],
      _heading('For sale near you'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final g in [null, ...grades])
            ChoiceChip(
              label: Text(g ?? 'All'),
              selected: grade == g,
              onSelected: (_) => setState(() => grade = g),
              selectedColor: _green,
              labelStyle: TextStyle(
                color: grade == g ? Colors.white : _muted,
                fontWeight: FontWeight.w600,
              ),
              showCheckmark: false,
              shape: const StadiumBorder(),
              side: BorderSide(
                color: grade == g ? _green : const Color(0xFFCFE0D5),
              ),
              backgroundColor: Colors.white,
            ),
        ],
      ),
      const SizedBox(height: 10),
      if (listings.isEmpty)
        _note('Nothing for sale in this grade now.')
      else
        _list([
          for (final l in listings)
            () {
              final price = market.samplePrice(l);
              final diff = l.priceDelta;
              return _row(
                key: Key('sample-${l.id}'),
                title: '${l.productType} · ${formatKg(market.sampleKgLeft(l))}',
                sub: '${l.place} · ${l.km.round()} km',
                sub2: diff == 0
                    ? 'At market'
                    : diff > 0
                    ? '${formatRupees(diff)} over market'
                    : '${formatRupees(-diff)} under market',
                sub2Color: diff > 0
                    ? _red
                    : diff < 0
                    ? _green
                    : _muted,
                trailing: formatRupees(price),
                trailingColor: _green,
                onTap: () => _push(SampleListingPage(sampleId: l.id)),
              );
            }(),
        ]),
      _heading('Your wanted posts'),
      if (wanted.isEmpty)
        _note('Tap "Post what you want" and growers will offer you stock.')
      else
        _list([
          for (final w in wanted)
            _row(
              title: '${w.productType} · ${formatKg(w.kg)}',
              sub:
                  'Up to ${formatRupees(w.maxPrice)}/kg · '
                  '${formatKg(w.offeredKg)} offered by ${w.responses.length} growers',
              trailing: '›',
              onTap: () => _push(WantedPage(wantedId: w.id)),
            ),
        ]),
      if (done.isNotEmpty) ...[
        _heading('Finished'),
        _list([for (final d in done) _dealRow(d)]),
      ],
    ];
  }

  // ---------------------------------------------------------------------------
  // Pieces

  Widget _dealRow(MarketDeal d) {
    final turn = market.myTurn(d);
    return _row(
      key: Key('deal-${d.id}'),
      title: '${d.otherShown} · ${d.productType} · ${formatKg(d.finalKg)}',
      sub: turn ?? market.statusLine(d),
      sub2Color: null,
      subColor: d.status == DealStatus.cancelled
          ? _red
          : turn != null
          ? _orange
          : _muted,
      trailing: '${formatRupees(d.price)}/kg',
      onTap: () => _push(DealPage(dealId: d.id)),
    );
  }

  Widget _heading(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
    child: Text(
      t,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    ),
  );

  Widget _note(String t) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _line),
    ),
    child: Text(
      t,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13, color: _muted),
    ),
  );

  Widget _list(List<Widget> rows) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _line),
    ),
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: Color(0xFFF0F3F1)),
          rows[i],
        ],
      ],
    ),
  );

  Widget _row({
    Key? key,
    required String title,
    required String sub,
    Color? subColor,
    String? sub2,
    Color? sub2Color,
    required String trailing,
    Color? trailingColor,
    VoidCallback? onTap,
  }) => InkWell(
    key: key,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: TextStyle(fontSize: 12, color: subColor ?? _muted),
                ),
                if (sub2 != null)
                  Text(
                    sub2,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: sub2Color ?? _muted,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            trailing,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: trailingColor,
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _tag(String t, Color fg, Color bg) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
  decoration: BoxDecoration(
    color: bg,
    borderRadius: BorderRadius.circular(999),
  ),
  child: Text(
    t,
    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
  ),
);

Widget _kv(String k, String v) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: Row(
    children: [
      Expanded(
        child: Text(k, style: const TextStyle(fontSize: 13, color: _muted)),
      ),
      Text(
        v,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ],
  ),
);

/// A listing by another grower, as a buyer sees it.
class SampleListingPage extends StatelessWidget {
  final String sampleId;

  const SampleListingPage({super.key, required this.sampleId});

  @override
  Widget build(BuildContext context) {
    final market = MarketService.instance;
    final l = market.sampleListingById(sampleId)!;
    final price = market.samplePrice(l);
    final left = market.sampleKgLeft(l);
    final until = DateUtils.dateOnly(DateTime.now())
        .add(Duration(days: l.daysLeft));
    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: Text(l.productType),
        backgroundColor: SheetStyle.background,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: _tag(
                l.daysLeft <= 1 ? 'Ends today' : '${l.daysLeft} days left',
                _orange,
                const Color(0xFFF5EDE1),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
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
                      formatRupees(price),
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
                      formatKg(left),
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Text(
                  'Market today ${formatRupees(MarketService.rateOf(l.productType))} · '
                  'Total ${formatRupees(price * left)}',
                  style: const TextStyle(fontSize: 13, color: _muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _line),
            ),
            child: Column(
              children: [
                _kv('Place', '${l.place} · ${l.km.round()} km'),
                _kv('Available until', formatDate(until)),
                _kv('Pickup', 'Buyer picks up'),
                _kv('Payment', l.paymentTerms),
                _kv('Seller', 'Grower · ${l.deals} deals'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'You can offer for part of it. The grower’s name shows once the '
            'deal is made.',
            style: TextStyle(fontSize: 12, color: _muted),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('make-offer'),
            onPressed: () async {
              final id = await showMakeOfferSheet(context, sampleId);
              if (id == null || !context.mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => DealPage(dealId: id)),
              );
            },
            style: FilledButton.styleFrom(
              backgroundColor: _green,
              minimumSize: const Size(0, 50),
              shape: const StadiumBorder(),
            ),
            child: const Text('Make offer'),
          ),
        ],
      ),
    );
  }
}

/// My wanted post and the growers' answers.
class WantedPage extends StatefulWidget {
  final String wantedId;

  const WantedPage({super.key, required this.wantedId});

  @override
  State<WantedPage> createState() => _WantedPageState();
}

class _WantedPageState extends State<WantedPage> {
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
    final w = market.wantedById(widget.wantedId)!;
    final waiting = [
      for (var i = 0; i < w.responses.length; i++)
        if (w.responses[i].dealId == null) i,
    ];
    final share = w.kg <= 0 ? 0.0 : (w.offeredKg / w.kg).clamp(0.0, 1.0);
    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Your wanted post'),
        backgroundColor: SheetStyle.background,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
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
                Text(
                  '${w.productType} · ${formatKg(w.kg)}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Up to ${formatRupees(w.maxPrice)}/kg · by ${formatDate(w.by)}',
                  style: const TextStyle(fontSize: 13, color: _muted),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: share,
                    minHeight: 8,
                    color: _green,
                    backgroundColor: const Color(0xFFE1E8E3),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatKg(w.offeredKg)} offered by ${w.responses.length} growers',
                  style: const TextStyle(fontSize: 12, color: _muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < w.responses.length; i++)
            () {
              final r = w.responses[i];
              final dealId = r.dealId;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _line),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${r.place} · ${formatKg(r.kg)}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${r.km.round()} km · ${formatRupees(r.price)}/kg · '
                            '${formatRupees(r.price * r.kg)}',
                            style: const TextStyle(fontSize: 12, color: _muted),
                          ),
                        ],
                      ),
                    ),
                    if (dealId == null)
                      FilledButton(
                        key: Key('accept-response-$i'),
                        onPressed: () =>
                            _run(() => market.acceptResponse(w.id, i)),
                        style: FilledButton.styleFrom(
                          backgroundColor: _green,
                          shape: const StadiumBorder(),
                        ),
                        child: const Text('Accept'),
                      )
                    else
                      TextButton(
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DealPage(dealId: dealId),
                            ),
                          );
                          if (mounted) setState(() {});
                        },
                        child: const Text('Open deal'),
                      ),
                  ],
                ),
              );
            }(),
          if (waiting.length > 1) ...[
            const SizedBox(height: 6),
            FilledButton(
              key: const Key('accept-all'),
              onPressed: () => _run(() {
                for (final i in waiting) {
                  market.acceptResponse(w.id, i);
                }
              }),
              style: FilledButton.styleFrom(
                backgroundColor: _green,
                minimumSize: const Size(0, 48),
                shape: const StadiumBorder(),
              ),
              child: Text(
                'Accept all ${waiting.length} · '
                '${formatKg(waiting.fold<double>(0, (t, i) => t + w.responses[i].kg))}',
              ),
            ),
          ],
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: () {
                _run(() => market.closeWanted(w.id));
                Navigator.pop(context);
              },
              style: TextButton.styleFrom(foregroundColor: _red),
              child: const Text('Close this post'),
            ),
          ),
        ],
      ),
    );
  }
}
