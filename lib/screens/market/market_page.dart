import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/sell_listing.dart';
import '../../services/account_service.dart';
import '../../services/grower_inventory_service.dart';
import '../../services/online_deals.dart';
import '../../services/online_wanted.dart';
import '../../services/purchase_service.dart';
import '../../services/sales_service.dart';
import '../../widgets/sheet_widgets.dart';
import '../grower/post_listing_sheet.dart';
import 'online_deal_page.dart';
import 'online_wanted_page.dart';

const _green = Color(0xFF1F6B45);
const _red = Color(0xFFB5473A);
const _purple = Color(0xFF7A4FA3);
const _muted = Color(0xFF5D6A61);
const _line = Color(0xFFE5EAE6);

/// The grower's market: selling only (growers don't buy rubber here).
/// Offers from dealers, my listings, and dealers' wanted posts, all with
/// real people on RubberLink.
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
            'Sell to dealers near you. Deals go into your Khata when the '
            'rubber is picked up.',
            style: TextStyle(fontSize: 12, color: _muted),
          ),
          SizedBox(height: 4),
          SellingView(),
        ],
      ),
    );
  }
}

/// "+ Post listing": posts from My Stock; the listing goes online.
class PostListingButton extends StatelessWidget {
  final VoidCallback onPosted;

  const PostListingButton({super.key, required this.onPosted});

  @override
  Widget build(BuildContext context) => FloatingActionButton.extended(
    key: const Key('market-fab'),
    onPressed: () async {
      final l = await showPostListingSheet(context);
      if (!context.mounted || l == null) return;
      onPosted();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l.displayId} is in the market')),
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

/// The selling side of the market: offers and deals, my listings, and
/// dealers' wanted posts. Growers sell to dealers; dealers ([forDealer])
/// sell to other dealers too and also see their month's margin. No
/// scrolling of its own: it sits in a page's list.
class SellingView extends StatefulWidget {
  final bool forDealer;

  const SellingView({super.key, this.forDealer = false});

  @override
  State<SellingView> createState() => _SellingViewState();
}

class _SellingViewState extends State<SellingView> {
  final online = OnlineDeals.current;
  final wanted = OnlineWanted.current;

  @override
  void initState() {
    super.initState();
    online.addListener(_refresh); // offers come in live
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
    if (mounted) setState(() {});
  }

  /// My active listings in the market.
  List<SellListing> get _listings => GrowerInventoryService.instance.listings
      .where((l) => l.status == ListingStatus.active)
      .toList();

  @override
  Widget build(BuildContext context) {
    final dealer = widget.forDealer;
    final deals = online.selling();
    final posts = wanted.forSeller(AccountService.instance.account?.place);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Offers and deals'),
        if (deals.isEmpty)
          _note(
            online.isOnline
                ? 'No offers yet. Your listings are online: dealers send '
                      'offers here.'
                : 'The market needs the internet. Sign in to see offers.',
          )
        else
          OnlineDealList(
            deals: deals,
            onTap: (d) => _push(OnlineDealPage(dealId: d.id)),
          ),
        _heading('Your listings in the market'),
        if (_listings.isEmpty)
          _note('No listings. Tap "Post listing" to sell from My Stock.')
        else
          _list([
            for (final l in _listings)
              () {
                final held =
                    l.terms?.visibility == ListingVisibility.chosenBuyers;
                final offers = deals
                    .where(
                      (d) =>
                          d.isOpen && d.listingId.endsWith('_${l.listingId}'),
                    )
                    .length;
                return _row(
                  key: Key('my-listing-${l.listingId}'),
                  title:
                      '${l.displayId} · ${l.productType} · '
                      '${formatKg(l.listedQuantity)}',
                  sub: held
                      ? 'Held for a dealer’s wanted post'
                      : offers > 0
                      ? 'Online · $offers ${offers == 1 ? 'offer' : 'offers'}'
                      : 'Online · no offers yet',
                  subColor: held ? _purple : null,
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
        _heading('Buyers want'),
        if (posts.isEmpty)
          _note('No dealer has posted what they want right now.')
        else
          for (final p in posts)
            OnlineWantedCard(
              post: p,
              onOffer: () async {
                final id = await offerOnWanted(context, p);
                if (id == null || !context.mounted) return;
                await _push(OnlineDealPage(dealId: id));
              },
            ),
        if (dealer) ...[_heading('This month'), _month()],
      ],
    );
  }

  /// Bought vs sold, this month: kg and average price, and the margin per
  /// kg.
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
      _row(title: 'Bought', sub: 'Your purchases', trailing: line(bKg, bAvg)),
      _row(title: 'Sold', sub: 'Your sales', trailing: line(sKg, sAvg)),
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
  }) => Padding(
    key: key,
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
  );
}
