import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../services/market_service.dart';
import '../../services/online_deals.dart';
import '../../services/online_wanted.dart';
import '../../widgets/sheet_widgets.dart';
import 'online_deal_page.dart';

const _green = Color(0xFF1F6B45);
const _orange = Color(0xFFB87512);
const _purple = Color(0xFF7A4FA3);
const _muted = Color(0xFF5D6A61);
const _line = Color(0xFFE5EAE6);

String _plain(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

double? _num(TextEditingController c) =>
    double.tryParse(c.text.replaceAll(',', '').trim());

String _daysText(int d) => d <= 0
    ? 'Ends today'
    : d == 1
    ? '1 day left'
    : '$d days left';

/// The grades a dealer can ask for.
List<String> get wantedGrades =>
    {for (final l in MarketService.sampleListings) l.productType}.toList();

// -----------------------------------------------------------------------------
// Posting (dealer)

/// A dealer posts what they want. Returns the new post's id.
Future<String?> showOnlineWantedSheet(BuildContext context) =>
    showRubberSheet<String>(context, const _PostSheet());

class _PostSheet extends StatefulWidget {
  const _PostSheet();

  @override
  State<_PostSheet> createState() => _PostSheetState();
}

class _PostSheetState extends State<_PostSheet> {
  var grade = wantedGrades.first;
  final kg = TextEditingController();
  late final max = TextEditingController(
    text: _plain(MarketService.rateOf(grade)),
  );
  var days = 7;
  String? error;
  bool busy = false;

  @override
  void dispose() {
    kg.dispose();
    max.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final id = await OnlineWanted.current.post(
        productType: grade,
        kg: _num(kg) ?? 0,
        maxPrice: _num(max) ?? 0,
        days: days,
      );
      if (mounted) Navigator.pop(context, id);
    } on StateError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SheetLayout(
    key: const Key('online-wanted-sheet'),
    title: 'Post what you want',
    subtitle: 'Growers and dealers near you see it and offer from their stock.',
    error: error,
    buttonLabel: busy ? 'Posting…' : 'Post',
    onSave: busy ? null : _post,
    children: [
      const SheetSection('Grade'),
      SheetChoiceChips<String>(
        options: wantedGrades,
        selected: grade,
        labelOf: (g) => g,
        pill: true,
        onSelected: (g) => setState(() {
          grade = g;
          max.text = _plain(MarketService.rateOf(g));
        }),
      ),
      const SizedBox(height: 10),
      SheetTextField(
        key: const Key('wanted-kg'),
        label: 'How much',
        controller: kg,
        suffixText: 'kg',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      ),
      const SizedBox(height: 10),
      SheetTextField(
        key: const Key('wanted-max'),
        label: 'Up to (per kg)',
        controller: max,
        suffixText: '₹/kg',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      ),
      const SheetSection('Open for'),
      SheetChoiceChips<int>(
        options: const [3, 7, 14],
        selected: days,
        labelOf: (d) => '$d days',
        pill: true,
        onSelected: (d) => setState(() => days = d),
      ),
      const SizedBox(height: 8),
      const Text(
        'Your name shows only once a deal is made.',
        style: TextStyle(fontSize: 12, color: _muted),
      ),
    ],
  );
}

/// My wanted post: what I asked for, the offers on it, and Close.
class OnlineWantedPage extends StatefulWidget {
  final String postId;

  const OnlineWantedPage({super.key, required this.postId});

  @override
  State<OnlineWantedPage> createState() => _OnlineWantedPageState();
}

class _OnlineWantedPageState extends State<OnlineWantedPage> {
  final wanted = OnlineWanted.current;
  final deals = OnlineDeals.current;
  bool busy = false;

  Future<void> _close() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Close this post?'),
        content: const Text(
          'No new offers come in. Offers you already have stay open.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it open'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Close post'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      await wanted.close(widget.postId);
      if (mounted) Navigator.pop(context);
    } on StateError catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([wanted, deals]),
    builder: (context, _) {
      final p = wanted.byId(widget.postId);
      final offers = deals.offersOnWanted(widget.postId);
      final madeKg = offers
          .where((d) => d.isMade)
          .fold<double>(0, (t, d) => t + d.kg);
      return Scaffold(
        backgroundColor: SheetStyle.background,
        appBar: AppBar(
          title: Text(p == null ? 'Wanted post' : 'Wanted · ${p.productType}'),
          backgroundColor: SheetStyle.background,
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (p == null)
              const Padding(
                padding: EdgeInsets.all(18),
                child: Text(
                  'This post is closed.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted),
                ),
              )
            else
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
                      '${p.productType} · ${formatKg(p.kg)}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Up to ${formatRupees(p.maxPrice)}/kg · '
                      '${_daysText(p.daysLeft(DateTime.now()))}',
                      style: const TextStyle(fontSize: 13, color: _muted),
                    ),
                    Text(
                      '${formatKg(madeKg)} bought so far from '
                      '${offers.where((d) => d.isMade).length} deals',
                      key: const Key('wanted-made-kg'),
                      style: const TextStyle(fontSize: 13, color: _muted),
                    ),
                  ],
                ),
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(2, 16, 2, 8),
              child: Text(
                'Offers',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            if (offers.isEmpty)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _line),
                ),
                child: const Text(
                  'No offers yet. Sellers near you see your post and offer '
                  'here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: _muted),
                ),
              )
            else
              OnlineDealList(
                deals: offers,
                onTap: (d) => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OnlineDealPage(dealId: d.id),
                  ),
                ),
              ),
            if (p != null) ...[
              const SizedBox(height: 18),
              OutlinedButton(
                key: const Key('wanted-close'),
                onPressed: busy ? null : _close,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: const StadiumBorder(),
                ),
                child: const Text('Close post'),
              ),
            ],
          ],
        ),
      );
    },
  );
}

// -----------------------------------------------------------------------------
// Answering (seller)

/// A card for someone's wanted post, for sellers.
class OnlineWantedCard extends StatelessWidget {
  final OnlineWantedPost post;
  final VoidCallback onOffer;

  const OnlineWantedCard({
    super.key,
    required this.post,
    required this.onOffer,
  });

  @override
  Widget build(BuildContext context) {
    final p = post;
    final have = MarketService.instance.availableKg(p.productType);
    final mine = OnlineDeals.current.myOfferOnWanted(p.id);
    return Container(
      key: Key('online-wanted-${p.id}'),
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
                  '${p.productType} · ${formatKg(p.kg)}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                'Up to ${formatRupees(p.maxPrice)}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _green,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Dealer in ${p.village}, ${p.block} · '
            '${_daysText(p.daysLeft(DateTime.now()))}',
            style: const TextStyle(fontSize: 12, color: _muted),
          ),
          Text(
            have > 0.5
                ? 'You have ${formatKg(have)} free in My Stock'
                : 'You have none of this grade free in My Stock',
            style: TextStyle(
              fontSize: 12,
              color: have > 0.5 ? _green : _orange,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: Key('online-wanted-offer-${p.id}'),
              onPressed: mine != null || have > 0.5 ? onOffer : null,
              style: FilledButton.styleFrom(
                backgroundColor: _purple,
                shape: const StadiumBorder(),
              ),
              child: Text(mine != null ? 'Open your offer' : 'Offer my stock'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens my offer on [p] if there is one, else asks kg, price and pickup
/// day and sends a new offer. Returns the deal id to open.
Future<String?> offerOnWanted(BuildContext context, OnlineWantedPost p) async {
  final mine = OnlineDeals.current.myOfferOnWanted(p.id);
  if (mine != null) return mine.id;
  return showRubberSheet<String>(context, _OfferSheet(post: p));
}

class _OfferSheet extends StatefulWidget {
  final OnlineWantedPost post;

  const _OfferSheet({required this.post});

  @override
  State<_OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends State<_OfferSheet> {
  late final have = MarketService.instance.availableKg(widget.post.productType);
  late final kg = TextEditingController(
    text: _plain(
      (have < widget.post.kg ? have : widget.post.kg).floorToDouble(),
    ),
  );
  late final price = TextEditingController(text: _plain(widget.post.maxPrice));
  var pickup = DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 1));
  String? error;
  bool busy = false;

  @override
  void dispose() {
    kg.dispose();
    price.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final id = await OnlineDeals.current.offerToWanted(
        widget.post,
        kg: _num(kg) ?? 0,
        price: _num(price) ?? 0,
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
    final p = widget.post;
    return SheetLayout(
      key: const Key('online-wanted-offer-sheet'),
      title: 'Offer my stock',
      subtitle:
          'They want ${formatKg(p.kg)} ${p.productType}, up to '
          '${formatRupees(p.maxPrice)}/kg. You have ${formatKg(have)} free.',
      error: error,
      buttonLabel: busy ? 'Sending…' : 'Send offer',
      onSave: busy ? null : _send,
      children: [
        SheetTextField(
          key: const Key('wanted-offer-kg'),
          label: 'How much',
          controller: kg,
          suffixText: 'kg',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 10),
        SheetTextField(
          key: const Key('wanted-offer-price'),
          label: 'Your price per kg',
          controller: price,
          suffixText: '₹/kg',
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
        Text(
          'The kg is held for this buyer until the deal ends. '
          'You confirm last.',
          style: const TextStyle(fontSize: 12, color: _muted),
        ),
      ],
    );
  }
}
