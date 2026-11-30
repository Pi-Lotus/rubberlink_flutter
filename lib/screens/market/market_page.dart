import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/market.dart';
import '../../services/account_service.dart';
import '../../services/market_service.dart';
import '../../services/online_deals.dart';
import '../../services/online_wanted.dart';
import '../../services/purchase_service.dart';
import '../../services/sales_service.dart';
import '../../widgets/sheet_widgets.dart';
import '../grower/post_listing_sheet.dart';
import 'deal_page.dart';
import 'market_sheets.dart';
import 'online_deal_page.dart';
import 'online_wanted_page.dart';

const _green = Color(0xFF1F6B45);
const _red = Color(0xFFB5473A);
const _orange = Color(0xFFB87512);
const _purple = Color(0xFF7A4FA3);
const _muted = Color(0xFF5D6A61);
const _line = Color(0xFFE5EAE6);

/// The grower's market: selling only (growers don't buy rubber here).
/// My listings, buyers' offers and deals, and buyers' wanted posts.
/// An on-phone demo: sample buyers answer straight away.
class MarketPage extends StatefulWidget {
  const MarketPage({super.key});

  @override
  State<MarketPage> createState() => _MarketPageState();
}

class _MarketPageState extends State<MarketPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Market'),
        backgroundColor: SheetStyle.background,
      ),
      floatingActionButton: PostListingButton(onPosted: () => setState(() {})),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: const [
          Text(
            'Demo market: sample buyers answer at once. '
            'Deals still go into your Khata and My Stock.',
            style: TextStyle(fontSize: 12, color: _muted),
          ),
          SizedBox(height: 4),
          SellingView(),
        ],
      ),
    );
  }
}

/// "+ Post listing": posts from My Stock, then sample buyers (factories
/// when [forDealer]) send their offers.
class PostListingButton extends StatelessWidget {
  final bool forDealer;
  final VoidCallback onPosted;

  const PostListingButton({
    super.key,
    this.forDealer = false,
    required this.onPosted,
  });

  @override
  Widget build(BuildContext context) => FloatingActionButton.extended(
    key: const Key('market-fab'),
    onPressed: () async {
      final l = await showPostListingSheet(context);
      if (!context.mounted || l == null) return;
      final n = MarketService.instance.receiveSampleOffers(toDealer: forDealer);
      onPosted();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${l.displayId} is in the market'
            '${n > 0 ? ' · a buyer already sent an offer' : ''}',
          ),
        ),
      );
    },
    backgroundColor: _green,
    foregroundColor: Colors.white,
    shape: const StadiumBorder(),
    icon: const Icon(Icons.add),
    label: const Text(
      'Post listing',
      style: TextStyle(fontWeight: FontWeight.w600),
    ),
  );
}

/// The selling side of the market: offers and deals, my listings, wanted
/// posts, finished deals. Growers sell to buyers; dealers ([forDealer])
/// sell to factories and bigger traders and also see their month's margin.
/// No scrolling of its own: it sits in a page's list.
class SellingView extends StatefulWidget {
  final bool forDealer;

  const SellingView({super.key, this.forDealer = false});

  @override
  State<SellingView> createState() => _SellingViewState();
}

class _SellingViewState extends State<SellingView> {
  final market = MarketService.instance;
  final online = OnlineDeals.current;
  final wanted = OnlineWanted.current;

  @override
  void initState() {
    super.initState();
    market.receiveSampleOffers(toDealer: widget.forDealer);
    online.addListener(_refresh); // real offers come in live
    wanted.addListener(_refresh);
  }

  @override
  void dispose() {
    online.removeListener(_refresh);
    wanted.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _push(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    final n = market.receiveSampleOffers(toDealer: widget.forDealer);
    setState(() {});
    if (n > 0) _snack(n == 1 ? 'A buyer sent an offer' : '$n new offers');
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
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
    final dealer = widget.forDealer;
    final real = online.selling();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (online.isOnline) ...[
          _heading('Offers on RubberLink'),
          if (real.isEmpty)
            _note(
              'No offers yet. Your listings are online: dealers send offers '
              'here.',
            )
          else
            OnlineDealList(
              deals: real,
              onTap: (d) => _push(OnlineDealPage(dealId: d.id)),
            ),
        ],
        _heading(
          online.isOnline ? 'Demo offers and deals' : 'Offers and deals',
        ),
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
        if (dealer)
          const Padding(
            padding: EdgeInsets.fromLTRB(2, 6, 2, 0),
            child: Text(
              'Listed rubber comes from My Stock, including what you bought '
              'from growers.',
              style: TextStyle(fontSize: 12, color: _muted),
            ),
          ),
        if (wanted.isOnline) ...[
          _heading('Buyers want on RubberLink'),
          if (wanted.forSeller(AccountService.instance.account?.place).isEmpty)
            _note('No dealer has posted what they want right now.')
          else
            for (final p in wanted.forSeller(
              AccountService.instance.account?.place,
            ))
              OnlineWantedCard(
                post: p,
                onOffer: () async {
                  final id = await offerOnWanted(context, p);
                  if (id == null || !context.mounted) return;
                  await _push(OnlineDealPage(dealId: id));
                },
              ),
        ],
        _heading(
          wanted.isOnline
              ? (dealer ? 'Demo: factories want' : 'Demo: buyers want')
              : (dealer ? 'Factories want' : 'Buyers want'),
        ),
        for (final w in MarketService.wantedFor(dealer: dealer)) _wantedCard(w),
        if (dealer) ...[_heading('This month'), _month()],
        if (done.isNotEmpty) ...[
          _heading('Finished'),
          _list([for (final d in done) _dealRow(d)]),
        ],
      ],
    );
  }

  /// Bought from growers vs sold, this month: kg and average price, and
  /// the margin per kg.
  Widget _month() {
    final now = DateTime.now();
    bool inMonth(DateTime d) => d.year == now.year && d.month == now.month;
    final bought = PurchaseService.instance.purchases
        .where((p) => inMonth(p.date))
        .toList();
    final sold = SalesService.instance.sales
        .where((s) => inMonth(s.date))
        .toList();
    final bKg = bought.fold<double>(0, (t, p) => t + p.kg);
    final bAmt = bought.fold<double>(0, (t, p) => t + p.amount);
    final sKg = sold.fold<double>(0, (t, s) => t + s.kg);
    final sAmt = sold.fold<double>(0, (t, s) => t + s.net);
    final bAvg = bKg > 0 ? bAmt / bKg : null;
    final sAvg = sKg > 0 ? sAmt / sKg : null;
    final margin = bAvg != null && sAvg != null ? sAvg - bAvg : null;
    String line(double kg, double? avg) => kg <= 0
        ? 'Nothing yet'
        : '${formatKg(kg)} · avg ${formatRupees(avg!.roundToDouble())}';
    return _list([
      _row(title: 'Bought', sub: 'From growers', trailing: line(bKg, bAvg)),
      _row(
        title: 'Sold',
        sub: 'To factories and traders',
        trailing: line(sKg, sAvg),
      ),
      _row(
        key: const Key('dealer-margin'),
        title: 'Margin',
        sub: 'Average sold minus average bought',
        trailing: margin == null
            ? '—'
            : '${margin >= 0 ? '+' : '−'}${formatRupees(margin.abs().roundToDouble())}/kg',
        trailingColor: margin == null
            ? null
            : margin >= 0
            ? _green
            : _red,
      ),
    ]);
  }

  static String _th(int n) => n == 1
      ? 'st'
      : n == 2
      ? 'nd'
      : n == 3
      ? 'rd'
      : 'th';

  Widget _wantedCard(SampleWanted w) {
    final b = MarketService.buyerOf(w);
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
  // Pieces

  Widget _dealRow(MarketDeal d) {
    final turn = market.myTurn(d);
    return _row(
      key: Key('deal-${d.id}'),
      title: '${d.otherShown} · ${d.productType} · ${formatKg(d.finalKg)}',
      sub: turn ?? market.statusLine(d),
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
