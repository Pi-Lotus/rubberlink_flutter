import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/market.dart';
import '../../services/account_service.dart';
import '../../services/market_service.dart';
import '../../services/online_deals.dart';
import '../../services/online_listings.dart';
import '../../services/online_wanted.dart';
import '../../widgets/sheet_widgets.dart';
import 'deal_page.dart';
import 'market_page.dart';
import 'market_sheets.dart';
import 'online_deal_page.dart';
import 'online_wanted_page.dart';

const _green = Color(0xFF1F6B45);
const _red = Color(0xFFB5473A);
const _orange = Color(0xFFB87512);
const _muted = Color(0xFF5D6A61);
const _line = Color(0xFFE5EAE6);

/// The dealer's market, with an I'm buying / I'm selling switch.
/// Buying: rubber for sale by growers near you, your deals, your wanted
/// posts. Selling: the same selling side growers have, but to factories
/// and bigger traders, plus the month's margin. An on-phone demo: sample
/// growers and factories answer straight away, and deals go into your
/// Khata and My Stock.
class DealerMarketPage extends StatefulWidget {
  const DealerMarketPage({super.key});

  @override
  State<DealerMarketPage> createState() => _DealerMarketPageState();
}

class _DealerMarketPageState extends State<DealerMarketPage> {
  final market = MarketService.instance;
  final online = OnlineListings.current;
  String? grade; // grade filter, null = all

  final onlineDeals = OnlineDeals.current;
  final onlineWanted = OnlineWanted.current;

  @override
  void initState() {
    super.initState();
    // New listings and the other side's answers show up live.
    online.addListener(_refresh);
    onlineDeals.addListener(_refresh);
    onlineWanted.addListener(_refresh);
  }

  @override
  void dispose() {
    online.removeListener(_refresh);
    onlineDeals.removeListener(_refresh);
    onlineWanted.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _push(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Something on that side waits on me.
  bool _needsMe(MarketSide s) =>
      market.dealsFor(s).any((d) => market.myTurn(d) != null) ||
      (s == MarketSide.buying ? onlineDeals.buying() : onlineDeals.selling())
          .any((d) => onlineDeals.myTurn(d) != null);

  @override
  Widget build(BuildContext context) {
    final buying = market.side == MarketSide.buying;
    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Market'),
        backgroundColor: SheetStyle.background,
      ),
      floatingActionButton: buying
          ? FloatingActionButton.extended(
              key: const Key('market-fab'),
              onPressed: _postWanted,
              backgroundColor: _green,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
              icon: const Icon(Icons.add),
              label: const Text(
                'Post what you want',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            )
          : PostListingButton(forDealer: true, onPosted: () => setState(() {})),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          _sideSwitch(),
          const SizedBox(height: 6),
          Text(
            buying
                ? 'Buy from growers near you. Demo: sample growers answer at '
                      'once; deals go into your Khata purchases and My Stock.'
                : 'Sell your stock to factories and bigger traders. Demo: '
                      'sample buyers answer at once; deals go into your Khata '
                      'sales.',
            style: const TextStyle(fontSize: 12, color: _muted),
          ),
          const SizedBox(height: 4),
          if (buying)
            ..._buying()
          else
            const SellingView(key: Key('dealer-selling'), forDealer: true),
        ],
      ),
    );
  }

  /// I'm buying / I'm selling, each with an orange dot when it needs me.
  Widget _sideSwitch() => Container(
    key: const Key('market-side'),
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: const Color(0xFFE1E8E3),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        for (final (s, label) in const [
          (MarketSide.buying, 'I’m buying'),
          (MarketSide.selling, 'I’m selling'),
        ])
          Expanded(
            child: Semantics(
              selected: market.side == s,
              button: true,
              child: Material(
                color: market.side == s ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => setState(() => market.side = s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: market.side == s
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: market.side == s ? _green : _muted,
                          ),
                        ),
                        if (_needsMe(s)) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: _orange,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Future<void> _postWanted() async {
    if (onlineWanted.isOnline) {
      final id = await showOnlineWantedSheet(context);
      if (!mounted || id == null) return;
      setState(() {});
      _snack('Posted · sellers near you can offer now');
      return;
    }
    final ok = await showWantedSheet(context);
    if (!mounted || ok != true) return;
    setState(() {});
    _snack('Posted · growers are answering');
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
    final real = online
        .forBuyer(AccountService.instance.account?.place)
        .where((l) => grade == null || l.productType == grade)
        .toList();
    final now = DateTime.now();
    final realDeals = onlineDeals.buying();
    return [
      if (realDeals.isNotEmpty) ...[
        _heading('Your offers on RubberLink'),
        OnlineDealList(
          deals: realDeals,
          onTap: (d) => _push(OnlineDealPage(dealId: d.id)),
        ),
      ],
      if (open.isNotEmpty) ...[
        _heading(online.isOnline ? 'Your demo deals' : 'Your deals'),
        _list([for (final d in open) _dealRow(d)]),
      ],
      if (online.isOnline) ...[
        _heading('For sale on RubberLink'),
        if (real.isEmpty)
          _note(
            'No one has rubber listed right now. New listings show here '
            'as soon as they’re posted.',
          )
        else
          _list([
            for (final l in real)
              () {
                final diff = l.price - MarketService.rateOf(l.productType);
                return _row(
                  key: Key('online-${l.id}'),
                  title: '${l.productType} · ${formatKg(l.kg)}',
                  sub:
                      '${l.village}, ${l.block} · '
                      '${l.byDealer ? 'Dealer' : 'Grower'}',
                  sub2: _daysText(l.daysLeft(now)),
                  sub2Color: l.daysLeft(now) <= 1 ? _orange : null,
                  trailing: formatRupees(l.price),
                  trailingColor: diff > 0 ? _red : _green,
                  onTap: () => _push(OnlineListingPage(listingId: l.id)),
                );
              }(),
          ]),
      ],
      _heading(
        online.isOnline ? 'Sample listings (demo)' : 'For sale near you',
      ),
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
      if (onlineWanted.isOnline) ...[
        _heading('Your wanted posts on RubberLink'),
        if (onlineWanted.mine().isEmpty)
          _note(
            'Tap "Post what you want" and sellers near you will offer '
            'you stock.',
          )
        else
          _list([
            for (final p in onlineWanted.mine())
              () {
                final offers = onlineDeals.offersOnWanted(p.id);
                final waiting = offers.any(
                  (d) => onlineDeals.myTurn(d) != null,
                );
                return _row(
                  key: Key('my-wanted-${p.id}'),
                  title: '${p.productType} · ${formatKg(p.kg)}',
                  sub:
                      'Up to ${formatRupees(p.maxPrice)}/kg · '
                      '${offers.length} offers',
                  subColor: waiting ? _orange : null,
                  trailing: '›',
                  onTap: () => _push(OnlineWantedPage(postId: p.id)),
                );
              }(),
          ]),
      ],
      _heading(
        onlineWanted.isOnline ? 'Demo wanted posts' : 'Your wanted posts',
      ),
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

String _daysText(int days) => days <= 0
    ? 'Ends today'
    : days == 1
    ? '1 day left'
    : '$days days left';

/// A real listing from someone on RubberLink, as a buyer sees it, with
/// Make offer (or Open your offer when there's one already).
class OnlineListingPage extends StatelessWidget {
  final String listingId;

  const OnlineListingPage({super.key, required this.listingId});

  @override
  Widget build(BuildContext context) {
    final online = OnlineListings.current;
    return ListenableBuilder(
      listenable: Listenable.merge([online, OnlineDeals.current]),
      builder: (context, _) {
        final l = online.byId(listingId);
        return Scaffold(
          backgroundColor: SheetStyle.background,
          appBar: AppBar(
            title: Text(l?.productType ?? 'Listing'),
            backgroundColor: SheetStyle.background,
            actions: [
              if (l != null)
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Center(
                    child: _tag(
                      _daysText(l.daysLeft(DateTime.now())),
                      _orange,
                      const Color(0xFFF5EDE1),
                    ),
                  ),
                ),
            ],
          ),
          body: l == null
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'This listing has ended or was taken down.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted),
                    ),
                  ),
                )
              : _body(l),
        );
      },
    );
  }

  Widget _body(OnlineListing l) {
    final rate = MarketService.rateOf(l.productType);
    final diff = l.price - rate;
    return ListView(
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
                    formatRupees(l.price),
                    key: const Key('online-price'),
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
                    formatKg(l.kg),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Text(
                'Market today ${formatRupees(rate)}'
                '${diff == 0
                    ? ''
                    : diff > 0
                    ? ' · ${formatRupees(diff)} over'
                    : ' · ${formatRupees(-diff)} under'}'
                ' · Total ${formatRupees(l.price * l.kg)}',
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
              _kv('Place', '${l.village}, ${l.block}'),
              _kv('District', l.place[1]),
              _kv('Available until', formatDate(l.until)),
              _kv('Pickup', l.delivery),
              _kv('Payment', l.payment),
              _kv('Seller', l.byDealer ? 'Dealer' : 'Grower'),
              if (l.listingNumber.isNotEmpty) _kv('Listing', l.listingNumber),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'The seller’s name and number show once a deal is made.',
          style: TextStyle(fontSize: 12, color: _muted),
        ),
        const SizedBox(height: 16),
        Builder(
          builder: (context) {
            final mine = OnlineDeals.current.myOpenDealOn(l.id);
            return FilledButton(
              key: const Key('online-make-offer'),
              onPressed: () async {
                if (mine != null) {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => OnlineDealPage(dealId: mine.id),
                    ),
                  );
                  return;
                }
                final id = await showOnlineOfferSheet(context, l);
                if (id == null || !context.mounted) return;
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => OnlineDealPage(dealId: id)),
                );
              },
              style: FilledButton.styleFrom(
                backgroundColor: _green,
                minimumSize: const Size(0, 50),
                shape: const StadiumBorder(),
              ),
              child: Text(mine != null ? 'Open your offer' : 'Make offer'),
            );
          },
        ),
      ],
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
