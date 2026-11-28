import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/transport_trip.dart';
import '../../services/express_sounds.dart';
import '../../services/grower_inventory_service.dart';
import '../../services/transport_service.dart';
import '../../widgets/express_icons.dart';
import '../../widgets/express_logo.dart';
import '../../widgets/sheet_widgets.dart';
import 'express_booking.dart';

/// RubberLink Express: move anything on demand. Rubber orders from the
/// Khata, other goods, vehicles near you, trips on the road and shared trucks.
class ExpressPage extends StatefulWidget {
  const ExpressPage({super.key});

  @override
  State<ExpressPage> createState() => _ExpressPageState();
}

class _ExpressPageState extends State<ExpressPage> {
  final service = TransportService.instance;

  Future<void> _go(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final orders = service.ordersToMove;
    final active = service.activeTrips;

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const ExpressLogo(),
        titleSpacing: 4,
        backgroundColor: SheetStyle.background,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        children: [
          const Text(
            'Move anything, on demand',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          const Text(
            'A vehicle at your door in about 30 minutes',
            style: TextStyle(fontSize: 13, color: ExpressStyle.muted),
          ),
          const SizedBox(height: 6),
          const ExpressLabel('What are you moving?'),

          // Same cards as the vehicles: three to a row, icon and name.
          ..._tileRows([
            ExpressTile(
              glyph: ExpressGlyph.rubber,
              title: 'Rubber',
              badge: orders.length,
              highlight: true,
              semanticsHint: orders.isEmpty
                  ? null
                  : '${orders.length} orders to move',
              onTap: () => _go(const ExpressRubberPage()),
            ),
            for (final k in const [
              (MoveKind.supplies, ExpressGlyph.supplies),
              (MoveKind.shop, ExpressGlyph.shop),
              (MoveKind.household, ExpressGlyph.household),
              (MoveKind.other, ExpressGlyph.other),
            ])
              ExpressTile(
                glyph: k.$2,
                title: k.$1.label,
                onTap: () => _go(
                  ExpressWorkInProgressPage(label: k.$1.label, glyph: k.$2),
                ),
              ),
          ]),

          const ExpressLabel('Vehicles near you'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, v)
                  in TransportService.vehicles.take(3).indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: ExpressTile(
                    glyph: ExpressIcon.forVehicle(v.key),
                    title: v.short,
                    semanticsHint:
                        'Up to ${v.capacityKg.round()} kilos, ${v.etaMinutes} minutes away',
                    onTap: () {
                      ExpressSounds.instance.play(
                        ExpressSounds.forVehicle(v.key),
                      );
                      _go(ExpressComingSoonPage(vehicle: v));
                    },
                  ),
                ),
              ],
            ],
          ),

          if (active.isNotEmpty) ...[
            const ExpressLabel('On the road'),
            for (final t in active) ...[
              _activeCard(t),
              const SizedBox(height: 8),
            ],
          ],

          if (service.shared.isNotEmpty) ...[
            const ExpressLabel('Shared today'),
            for (final s in service.shared) ...[
              _sharedCard(s),
              const SizedBox(height: 8),
            ],
          ],

          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ExpressTile(
                  glyph: ExpressGlyph.places,
                  title: 'My places',
                  onTap: () => _go(const ExpressPlacesPage()),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ExpressTile(
                  glyph: ExpressGlyph.history,
                  title: 'Past trips',
                  onTap: () => _go(const ExpressHistoryPage()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Lays cards out three to a row, same width as the vehicle cards, with
  /// every card in a row the same height.
  List<Widget> _tileRows(List<Widget> tiles) => [
    for (var r = 0; r < tiles.length; r += 3) ...[
      if (r > 0) const SizedBox(height: 8),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var c = 0; c < 3; c++) ...[
              if (c > 0) const SizedBox(width: 8),
              Expanded(
                child: r + c < tiles.length
                    ? tiles[r + c]
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      ),
    ],
  ];

  Widget _activeCard(TransportTrip t) {
    final v = TransportService.vehicleByKey(t.vehicleKey);
    return Material(
      color: ExpressStyle.amberBg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _go(ExpressTripPage(tripId: t.id)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              ExpressIcon(
                ExpressIcon.forVehicle(t.vehicleKey),
                color: ExpressStyle.orange,
                size: 26,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${t.what} → ${t.to}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${v.short} · ${t.step.label.toLowerCase()}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: ExpressStyle.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: ExpressStyle.orange),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sharedCard(SharedTrip s) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: ExpressStyle.greenBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.swap_horiz, color: ExpressStyle.green),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'To ${s.to} · ${s.time}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ExpressStyle.green,
                  ),
                ),
                Text(
                  '${s.going} ${s.going == 1 ? 'grower' : 'growers'} going · ${formatRupees(s.fare)} each',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF3C6B50),
                  ),
                ),
              ],
            ),
          ),
          s.joined
              ? OutlinedButton(
                  onPressed: null,
                  style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                  child: const Text('Joined'),
                )
              : FilledButton(
                  onPressed: () {
                    service.join(s.id);
                    setState(() {});
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Joined · your load goes with the ${s.time} truck · ${formatRupees(s.fare)}',
                        ),
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: ExpressStyle.green,
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('Join'),
                ),
        ],
      ),
    );
  }
}

/// White card with a line icon, a name and a short line, like the vehicles.
class ExpressTile extends StatelessWidget {
  final ExpressGlyph glyph;
  final String title;

  /// Extra words for screen readers only (the card shows icon and name).
  final String? semanticsHint;

  /// Orange count in the top corner (e.g. orders to move); hidden at 0.
  final int badge;

  /// Stands out from the others: pale green, green outline, bold green name.
  final bool highlight;
  final VoidCallback? onTap;

  const ExpressTile({
    super.key,
    required this.glyph,
    required this.title,
    this.semanticsHint,
    this.badge = 0,
    this.highlight = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: highlight
            ? const [
                BoxShadow(
                  color: Color(0x241F6B45),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Material(
        color: highlight ? ExpressStyle.selectedBg : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: highlight
              ? const BorderSide(color: ExpressStyle.green, width: 1.5)
              : const BorderSide(color: ExpressStyle.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Stack(
            children: [
              if (badge > 0)
                Positioned(
                  top: 6,
                  right: 6,
                  child: ExcludeSemantics(
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 20),
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: ExpressStyle.orange,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$badge',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              _body(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Column(
          children: [
            ExpressIcon(glyph, size: 26, strokeWidth: highlight ? 2 : 1.7),
            const SizedBox(height: 3),
            Text(
              title,
              textAlign: TextAlign.center,
              semanticsLabel: semanticsHint == null
                  ? null
                  : '$title. $semanticsHint',
              style: highlight
                  ? const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                      color: ExpressStyle.green,
                    )
                  : const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Rubber: orders to move and free stock

class ExpressRubberPage extends StatefulWidget {
  const ExpressRubberPage({super.key});

  @override
  State<ExpressRubberPage> createState() => _ExpressRubberPageState();
}

class _ExpressRubberPageState extends State<ExpressRubberPage> {
  final service = TransportService.instance;

  Future<void> _after(Future<bool> f) async {
    await f;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final orders = service.ordersToMove;
    final inv = GrowerInventoryService.instance;
    final lots = [
      for (final s in inv.stockEntries)
        if (inv.availableQuantityForStock(s.stockId) > 0.0001)
          (s, inv.availableQuantityForStock(s.stockId)),
    ];

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Rubber'),
        backgroundColor: SheetStyle.background,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        children: [
          const Text(
            'Rubber you sold or bought that needs moving, and rubber in your stock.',
            style: TextStyle(fontSize: 13, color: ExpressStyle.muted),
          ),
          ExpressLabel(
            'Orders to move',
            trailing: Text(
              orders.isEmpty ? 'all booked' : '${orders.length} to book',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: orders.isEmpty
                    ? ExpressStyle.green
                    : ExpressStyle.orange,
              ),
            ),
          ),
          if (orders.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: ExpressStyle.card(),
              child: const Text(
                'Nothing to move. Sales and purchases from your Khata show up here.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: ExpressStyle.muted),
              ),
            ),
          for (final o in orders) ...[_orderCard(o), const SizedBox(height: 8)],

          const ExpressLabel('From your stock'),
          if (lots.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: ExpressStyle.card(),
              child: const Text(
                'No free stock. Add stock on My Stock first.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: ExpressStyle.muted),
              ),
            )
          else
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: ExpressStyle.card(),
              child: Column(
                children: [
                  for (final (i, l) in lots.indexed) ...[
                    if (i > 0)
                      const Divider(height: 1, color: ExpressStyle.divider),
                    ListTile(
                      leading: const ExpressIcon(ExpressGlyph.rubber, size: 26),
                      title: Text(
                        l.$1.productType,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${l.$1.lotNumber} · free stock',
                        style: const TextStyle(
                          fontSize: 12,
                          color: ExpressStyle.muted,
                        ),
                      ),
                      trailing: Text(
                        formatKg(l.$2),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onTap: () => _after(
                        startMove(
                          context,
                          kind: MoveKind.rubber,
                          rubber: (
                            '${l.$1.productType} · ${formatKg(l.$2)} · ${l.$1.lotNumber}',
                            l.$2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 12),
          ExpressAddButton(
            '+ Move rubber somewhere else',
            onTap: () => _after(startMove(context, kind: MoveKind.rubber)),
          ),
        ],
      ),
    );
  }

  Widget _orderCard(MoveOrder o) {
    final km = service.kmBetween(o.from, o.to);
    final best = TransportService.bestVehicleFor(o.kg);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 8),
      decoration: ExpressStyle.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExpressTag.forOrder(o),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${o.ref} · ${formatShortDate(o.date)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: ExpressStyle.muted,
                  ),
                ),
              ),
              Text(
                '${formatKg(o.kg)} ${o.productType}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${o.from} → ${o.to}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          Text(
            '${km.round()} km · ${best == null ? 'too heavy for one vehicle' : '${best.short} about ${formatRupees(TransportService.fareFor(best, km))}'}',
            style: const TextStyle(fontSize: 12, color: ExpressStyle.muted),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () {
                  service.markNoTransport(o.id);
                  setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${o.ref} removed · ${o.isSale ? 'buyer collects' : 'seller delivers'}',
                      ),
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  foregroundColor: ExpressStyle.muted,
                ),
                child: Text(o.isSale ? 'Buyer collects' : 'Seller delivers'),
              ),
              const SizedBox(width: 6),
              FilledButton(
                onPressed: () => _after(bookOrderTransport(context, o)),
                style: FilledButton.styleFrom(
                  backgroundColor: ExpressStyle.green,
                  shape: const StadiumBorder(),
                ),
                child: const Text('Book'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// My places

class ExpressPlacesPage extends StatefulWidget {
  const ExpressPlacesPage({super.key});

  @override
  State<ExpressPlacesPage> createState() => _ExpressPlacesPageState();
}

class _ExpressPlacesPageState extends State<ExpressPlacesPage> {
  Future<void> _after(Future<bool> f) async {
    await f;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final places = TransportService.instance.places;
    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('My places'),
        backgroundColor: SheetStyle.background,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(2, 0, 2, 8),
            child: Text(
              'Tap a place to send something there. Buyers and sellers from your Khata are added for you.',
              style: TextStyle(fontSize: 13, color: ExpressStyle.muted),
            ),
          ),
          ExpressPlaceList(
            places: places,
            onPick: (p) => _after(startMove(context, place: p)),
            empty: 'No places yet.',
          ),
          const SizedBox(height: 12),
          ExpressAddButton(
            '+ Add a new place',
            onTap: () => _after(startMove(context)),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Past trips

class ExpressHistoryPage extends StatelessWidget {
  const ExpressHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final past = TransportService.instance.pastTrips;
    final total = past.fold<double>(0, (t, x) => t + x.fare);
    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Past trips'),
        backgroundColor: SheetStyle.background,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        children: [
          if (past.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: ExpressStyle.card(),
              child: const Text(
                'No finished trips yet.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: ExpressStyle.muted),
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
              child: Text(
                '${past.length} ${past.length == 1 ? 'trip' : 'trips'} · ${formatRupees(total)} in fares',
                style: const TextStyle(fontSize: 13, color: ExpressStyle.muted),
              ),
            ),
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: ExpressStyle.card(),
              child: Column(
                children: [
                  for (final (i, t) in past.indexed) ...[
                    if (i > 0)
                      const Divider(height: 1, color: ExpressStyle.divider),
                    ListTile(
                      leading: ExpressIcon(
                        ExpressIcon.forVehicle(t.vehicleKey),
                        size: 26,
                      ),
                      title: Text(
                        '${t.what} → ${t.to}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${formatShortDate(t.deliveredAt ?? t.bookedAt)} · '
                        '${TransportService.vehicleByKey(t.vehicleKey).short}'
                        '${t.orderRef == null ? '' : ' · ${t.orderRef}'} · ${t.payer.label}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: ExpressStyle.muted,
                        ),
                      ),
                      trailing: Text(
                        formatRupees(t.fare),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ExpressTripPage(tripId: t.id),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// A vehicle that isn't running here yet

class ExpressComingSoonPage extends StatefulWidget {
  final TransportVehicle vehicle;

  const ExpressComingSoonPage({super.key, required this.vehicle});

  @override
  State<ExpressComingSoonPage> createState() => _ExpressComingSoonPageState();
}

class _ExpressComingSoonPageState extends State<ExpressComingSoonPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drive = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  bool notify = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _drive.value = 0.5;
      _drive.stop();
    } else if (!_drive.isAnimating) {
      _drive.repeat();
    }
  }

  @override
  void dispose() {
    _drive.dispose();
    super.dispose();
  }

  void _notify() {
    if (notify) {
      Navigator.pop(context);
      return;
    }
    setState(() => notify = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Done · we’ll message you when it starts near Mohanpur'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.vehicle;
    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: Text(v.short),
        backgroundColor: SheetStyle.background,
      ),
      bottomNavigationBar: ExpressBottomButton(
        label: notify ? 'We’ll let you know ✓' : 'Notify me',
        onPressed: _notify,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        children: [
          // The vehicle drives across a road, over and over.
          Container(
            height: 120,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFFE3EEE7),
              borderRadius: BorderRadius.circular(20),
            ),
            child: LayoutBuilder(
              builder: (context, box) => AnimatedBuilder(
                animation: _drive,
                builder: (context, _) {
                  final t = _drive.value;
                  const ease = Cubic(0.45, 0, 0.25, 1);
                  // In from the left, pause in the middle, out to the right.
                  final double dx = t < 0.45
                      ? -140 * (1 - ease.transform(t / 0.45))
                      : t < 0.6
                      ? 0
                      : 160 * ease.transform((t - 0.6) / 0.4);
                  final double op = t < 0.2
                      ? t / 0.2
                      : t > 0.8
                      ? (1 - t) / 0.2
                      : 1;
                  return Stack(
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 26,
                        child: Row(
                          children: [
                            // 16px dash + 12px gap; only as many as fit.
                            for (var i = 0; i < box.maxWidth ~/ 28; i++)
                              Container(
                                width: 16,
                                height: 3,
                                margin: const EdgeInsets.only(right: 12),
                                color: Colors.white,
                              ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: box.maxWidth / 2 - 36 + dx,
                        top: 22,
                        child: Opacity(
                          opacity: op.clamp(0, 1).toDouble(),
                          child: ExpressIcon(
                            ExpressIcon.forVehicle(v.key),
                            size: 72,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: ExpressStyle.amberBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'COMING SOON',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: ExpressStyle.orange,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Coming soon in your area',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            '${v.short} rides (up to ${v.capacityKg.round()} kg) aren’t running near you yet. '
            'We’re signing up drivers around Mohanpur and will start soon.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: ExpressStyle.muted,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            notify
                ? 'You’ll get a message when ${v.short} rides start here.'
                : 'Tap "Notify me" to hear first when it starts.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: ExpressStyle.muted),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// A service that isn't ready yet (Farm supplies, Shop goods, …)

class ExpressWorkInProgressPage extends StatefulWidget {
  final String label;
  final ExpressGlyph glyph;

  const ExpressWorkInProgressPage({
    super.key,
    required this.label,
    required this.glyph,
  });

  @override
  State<ExpressWorkInProgressPage> createState() =>
      _ExpressWorkInProgressPageState();
}

class _ExpressWorkInProgressPageState extends State<ExpressWorkInProgressPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  bool notify = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _bob.stop();
    } else if (!_bob.isAnimating) {
      _bob.repeat();
    }
  }

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  void _notify() {
    if (notify) {
      Navigator.pop(context);
      return;
    }
    setState(() => notify = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Done · we’ll message you when it’s ready')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: Text(widget.label),
        backgroundColor: SheetStyle.background,
      ),
      bottomNavigationBar: ExpressBottomButton(
        label: notify ? 'We’ll let you know ✓' : 'Notify me',
        onPressed: _notify,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        children: [
          // The service icon gently bobs on a striped "under construction" panel.
          Container(
            height: 120,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFFE3EEE7),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Positioned.fill(
                  child: CustomPaint(painter: _StripePainter()),
                ),
                AnimatedBuilder(
                  animation: _bob,
                  builder: (context, child) {
                    final t = _bob.value * 2 * math.pi;
                    return Transform.translate(
                      offset: Offset(0, -3 * math.sin(t).abs()),
                      child: Transform.rotate(
                        angle: 0.05 * math.sin(t),
                        child: child,
                      ),
                    );
                  },
                  child: ExpressIcon(widget.glyph, size: 62, strokeWidth: 1.5),
                ),
                Positioned(
                  right: 16,
                  bottom: 14,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      color: ExpressStyle.amberBg,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.build_outlined,
                      size: 18,
                      color: ExpressStyle.orange,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: ExpressStyle.amberBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'WORK IN PROGRESS',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: ExpressStyle.orange,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'We’re building this',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            '${widget.label} moves are still being built. '
            'For now, Express moves rubber: your sales, purchases and stock.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: ExpressStyle.muted,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            notify
                ? 'You’ll get a message when ${widget.label} is ready.'
                : 'Tap "Notify me" to hear first when it’s ready.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: ExpressStyle.muted),
          ),
        ],
      ),
    );
  }
}

/// Faint orange diagonal stripes, like a work zone.
class _StripePainter extends CustomPainter {
  const _StripePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x1AB87512)
      ..strokeWidth = 18;
    for (double x = -size.height; x < size.width + size.height; x += 36) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
    }
  }

  @override
  bool shouldRepaint(_StripePainter old) => false;
}
