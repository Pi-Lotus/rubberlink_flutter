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

/// The grower's market: selling only (growers don't buy rubber here).
/// My listings, buyers' offers and deals, and buyers' wanted posts.
/// An on-phone demo: sample buyers answer straight away.
class MarketPage extends StatefulWidget {
  const MarketPage({super.key});

  @override
  State<MarketPage> createState() => _MarketPageState();
}

class _MarketPageState extends State<MarketPage> {
  final market = MarketService.instance;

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
    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Market'),
        backgroundColor: SheetStyle.background,
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('market-fab'),
        onPressed: _postListing,
        backgroundColor: _green,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.add),
        label: const Text(
          'Post listing',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          const Text(
            'Demo market: sample buyers answer at once. '
            'Deals still go into your Khata and My Stock.',
            style: TextStyle(fontSize: 12, color: _muted),
          ),
          const SizedBox(height: 4),
          ..._selling(),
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
