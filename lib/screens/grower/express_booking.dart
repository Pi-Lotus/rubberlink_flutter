import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/transport_trip.dart';
import '../../services/express_sounds.dart';
import '../../services/transport_service.dart';
import '../../widgets/express_icons.dart';
import '../../widgets/sheet_widgets.dart';

// -----------------------------------------------------------------------------
// Shared look

class ExpressStyle {
  static const Color green = Color(0xFF1F6B45);
  static const Color ink = Color(0xFF1D2420);
  static const Color muted = Color(0xFF6B756F);
  static const Color label = Color(0xFF5D6A61);
  static const Color line = Color(0xFFE5EAE6);
  static const Color divider = Color(0xFFF0F3F1);
  static const Color orange = Color(0xFFB87512);
  static const Color red = Color(0xFFB5473A);
  static const Color amberBg = Color(0xFFFBF1E1);
  static const Color greenBg = Color(0xFFE8F0EB);
  static const Color selectedBg = Color(0xFFF3FAF5);

  static BoxDecoration card({Color color = Colors.white, Color? border}) =>
      BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border ?? line),
      );
}

/// Small grey heading above a block.
class ExpressLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const ExpressLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 16, 2, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: ExpressStyle.label,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Sale / Purchase / Other pill.
class ExpressTag extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;

  const ExpressTag(this.text, {super.key, required this.bg, required this.fg});

  factory ExpressTag.forOrder(MoveOrder o) => o.isSale
      ? const ExpressTag('Sale', bg: Color(0xFFE3EEE7), fg: ExpressStyle.green)
      : const ExpressTag(
          'Purchase',
          bg: ExpressStyle.amberBg,
          fg: ExpressStyle.orange,
        );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

/// Green full-width bottom button.
class ExpressBottomButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  const ExpressBottomButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.secondaryLabel,
    this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Row(
          children: [
            if (secondaryLabel != null) ...[
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: OutlinedButton(
                    onPressed: onSecondary,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ExpressStyle.red,
                      side: const BorderSide(
                        color: Color(0xFFE9C3BD),
                        width: 1.5,
                      ),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text(secondaryLabel!),
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 7,
              child: SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: onPressed,
                  style: FilledButton.styleFrom(
                    backgroundColor: ExpressStyle.green,
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(label),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Starting a move

/// Everything known about a move before a vehicle is chosen.
class MoveDraft {
  final String from;
  final String to;
  final MoveKind kind;
  final String what;
  final double kg;
  final bool approxKg;
  final MoveOrder? order;

  const MoveDraft({
    required this.from,
    required this.to,
    required this.kind,
    required this.what,
    required this.kg,
    this.approxKg = false,
    this.order,
  });

  factory MoveDraft.fromOrder(MoveOrder o) => MoveDraft(
    from: o.from,
    to: o.to,
    kind: MoveKind.rubber,
    what: '${o.productType} · ${formatKg(o.kg)}',
    kg: o.kg,
    order: o,
  );

  String get loadText => '${approxKg ? 'about ' : ''}${formatKg(kg)}';
}

/// Book transport for a sale or purchase. Returns true when a trip was booked.
Future<bool> bookOrderTransport(BuildContext context, MoveOrder order) async {
  return _bookAndTrack(context, MoveDraft.fromOrder(order));
}

/// Opens the vehicle page; once booked, shows the trip until it's closed.
Future<bool> _bookAndTrack(BuildContext context, MoveDraft draft) async {
  final tripId = await Navigator.push<String>(
    context,
    MaterialPageRoute(builder: (_) => ExpressBookPage(draft: draft)),
  );
  if (tripId == null || !context.mounted) return false;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ExpressTripPage(tripId: tripId, justBooked: true),
    ),
  );
  return true;
}

/// Where → what → vehicle, for anything that isn't a sale or purchase.
/// Give [rubber] (what, kg) when the load is already known (a stock lot).
Future<bool> startMove(
  BuildContext context, {
  MoveKind kind = MoveKind.other,
  TransportPlace? place,
  (String, double)? rubber,
}) async {
  final to =
      place ??
      await Navigator.push<TransportPlace>(
        context,
        MaterialPageRoute(builder: (_) => const ExpressWherePage()),
      );
  if (to == null || !context.mounted) return false;

  MoveDraft? draft;
  if (rubber != null) {
    draft = MoveDraft(
      from: TransportService.home,
      to: to.name,
      kind: MoveKind.rubber,
      what: rubber.$1,
      kg: rubber.$2,
    );
  } else {
    draft = await showRubberSheet<MoveDraft>(
      context,
      MoveDetailsSheet(kind: kind, to: to),
    );
  }
  if (draft == null || !context.mounted) return false;

  return _bookAndTrack(context, draft);
}

// -----------------------------------------------------------------------------
// Where to?

class ExpressWherePage extends StatefulWidget {
  const ExpressWherePage({super.key});

  @override
  State<ExpressWherePage> createState() => _ExpressWherePageState();
}

class _ExpressWherePageState extends State<ExpressWherePage> {
  final controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final service = TransportService.instance;
    final q = controller.text.trim().toLowerCase();
    final places = service.places
        .where((p) => q.isEmpty || p.name.toLowerCase().contains(q))
        .toList();
    final isNew =
        q.length > 1 && !service.places.any((p) => p.name.toLowerCase() == q);

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Where to?'),
        backgroundColor: SheetStyle.background,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            decoration: ExpressStyle.card(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    _Dot(square: false),
                    SizedBox(width: 10),
                    Text(
                      'From · ${TransportService.homeLine}',
                      style: TextStyle(fontSize: 13),
                    ),
                  ],
                ),
                Container(
                  width: 2,
                  height: 10,
                  margin: const EdgeInsets.only(left: 4, top: 3),
                  color: const Color(0xFFC9D3CC),
                ),
                Row(
                  children: [
                    const _Dot(square: true),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: controller,
                        autofocus: true,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          hintText: 'To: search a place or party',
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (isNew) ...[
            const SizedBox(height: 10),
            _DashedButton(
              label: '+ Use "${controller.text.trim()}" as a new place',
              onTap: () =>
                  Navigator.pop(context, service.addPlace(controller.text)),
            ),
          ],
          const ExpressLabel('Your places and parties'),
          ExpressPlaceList(
            places: places,
            onPick: (p) => Navigator.pop(context, p),
            empty: 'No place matches. Type the full name to add it.',
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final bool square;
  const _Dot({required this.square});

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      color: square ? ExpressStyle.red : ExpressStyle.green,
      shape: square ? BoxShape.rectangle : BoxShape.circle,
      borderRadius: square ? BorderRadius.circular(2) : null,
    ),
  );
}

class _DashedButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _DashedButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFC9D3CC), width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: ExpressStyle.green,
            ),
          ),
        ),
      ),
    );
  }
}

/// Dashed "+ …" button, used on Express pages.
class ExpressAddButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const ExpressAddButton(this.label, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) =>
      _DashedButton(label: label, onTap: onTap);
}

/// White card of places, each with its distance from the farm.
class ExpressPlaceList extends StatelessWidget {
  final List<TransportPlace> places;
  final ValueChanged<TransportPlace> onPick;
  final String empty;

  const ExpressPlaceList({
    super.key,
    required this.places,
    required this.onPick,
    required this.empty,
  });

  @override
  Widget build(BuildContext context) {
    if (places.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: ExpressStyle.card(),
        child: Text(
          empty,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: ExpressStyle.muted),
        ),
      );
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: ExpressStyle.card(),
      child: Column(
        children: [
          for (final (i, p) in places.indexed) ...[
            if (i > 0) const Divider(height: 1, color: ExpressStyle.divider),
            InkWell(
              onTap: () => onPick(p),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE3EEE7),
                        shape: BoxShape.circle,
                      ),
                      child: const ExpressIcon(ExpressGlyph.places, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.name,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            p.kind,
                            style: const TextStyle(
                              fontSize: 12,
                              color: ExpressStyle.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${p.km.round()} km',
                      style: const TextStyle(
                        fontSize: 12,
                        color: ExpressStyle.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// What are you moving?

class MoveDetailsSheet extends StatefulWidget {
  final MoveKind kind;
  final TransportPlace to;

  const MoveDetailsSheet({super.key, required this.kind, required this.to});

  @override
  State<MoveDetailsSheet> createState() => _MoveDetailsSheetState();
}

class _MoveDetailsSheetState extends State<MoveDetailsSheet> {
  final desc = TextEditingController();
  late MoveKind kind = widget.kind;
  int band = 1;
  String? error;

  @override
  void dispose() {
    desc.dispose();
    super.dispose();
  }

  String get _hint => switch (kind) {
    MoveKind.rubber => 'Sheets from the smoke house',
    MoveKind.supplies => 'Fertiliser, 6 bags',
    MoveKind.shop => 'Groceries, 4 boxes',
    MoveKind.household => 'A cupboard and 2 chairs',
    MoveKind.other => 'What is it?',
  };

  void _save() {
    final text = desc.text.trim();
    if (text.isEmpty) {
      setState(() => error = 'Say what it is, in a few words.');
      return;
    }
    Navigator.pop(
      context,
      MoveDraft(
        from: TransportService.home,
        to: widget.to.name,
        kind: kind,
        what: text,
        kg: TransportService.weightBands[band].$2,
        approxKg: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SheetLayout(
      title: 'What are you moving?',
      subtitle:
          '${TransportService.home} → ${widget.to.name} · ${widget.to.km.round()} km',
      error: error,
      buttonLabel: 'Choose vehicle',
      onSave: _save,
      children: [
        const SheetSection('Kind'),
        SheetChoiceChips<MoveKind>(
          options: MoveKind.values,
          selected: kind,
          labelOf: (k) => k.label,
          onSelected: (k) => setState(() => kind = k),
        ),
        const SizedBox(height: 14),
        SheetTextField(
          label: 'What is it?',
          controller: desc,
          hintText: _hint,
          textCapitalization: TextCapitalization.sentences,
        ),
        const SheetSection('About how heavy?'),
        SheetChoiceChips<int>(
          options: [
            for (var i = 0; i < TransportService.weightBands.length; i++) i,
          ],
          selected: band,
          labelOf: (i) => TransportService.weightBands[i].$1,
          onSelected: (i) => setState(() => band = i),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Choose vehicle and book

class ExpressBookPage extends StatefulWidget {
  final MoveDraft draft;

  const ExpressBookPage({super.key, required this.draft});

  @override
  State<ExpressBookPage> createState() => _ExpressBookPageState();
}

class _ExpressBookPageState extends State<ExpressBookPage> {
  final service = TransportService.instance;
  late String? vehicleKey = TransportService.bestVehicleFor(widget.draft.kg)
      ?.key;
  FarePayer payer = FarePayer.me;
  String when = TransportService.whenOptions.first;

  MoveDraft get d => widget.draft;

  List<FarePayer> get _payers {
    final o = d.order;
    if (o == null) return const [FarePayer.me];
    return o.isSale
        ? const [FarePayer.me, FarePayer.buyer]
        : const [FarePayer.me, FarePayer.seller];
  }

  Future<void> _book() async {
    final key = vehicleKey;
    if (key == null) {
      _say('Too heavy for one vehicle. Split the load.');
      return;
    }
    try {
      ExpressSounds.instance.play(ExpressSounds.forVehicle(key));
      final trip = service.book(
        from: d.from,
        to: d.to,
        kind: d.kind,
        what: d.what,
        kg: d.kg,
        approxKg: d.approxKg,
        vehicleKey: key,
        payer: payer,
        when: when,
        order: d.order,
      );
      Navigator.pop(context, trip.id);
    } on StateError catch (e) {
      _say(e.message);
    }
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final km = service.kmBetween(d.from, d.to);
    final chosen = vehicleKey == null
        ? null
        : TransportService.vehicleByKey(vehicleKey!);

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Choose vehicle'),
        backgroundColor: SheetStyle.background,
      ),
      bottomNavigationBar: ExpressBottomButton(
        label: chosen == null
            ? 'No vehicle fits'
            : 'Book · ${formatRupees(TransportService.fareFor(chosen, km))}',
        onPressed: _book,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: ExpressStyle.card(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (d.order != null)
                      ExpressTag.forOrder(d.order!)
                    else
                      ExpressTag(
                        d.kind.label,
                        bg: const Color(0xFFE6EEF5),
                        fg: const Color(0xFF3478A5),
                      ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        d.order?.ref ?? 'Not an order',
                        style: const TextStyle(
                          fontSize: 12,
                          color: ExpressStyle.muted,
                        ),
                      ),
                    ),
                    Text(
                      d.loadText,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${d.from} → ${d.to}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${km.round()} km · ${d.what}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: ExpressStyle.muted,
                  ),
                ),
              ],
            ),
          ),
          const ExpressLabel('Vehicle'),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: ExpressStyle.card(),
            child: Column(
              children: [
                for (final (i, v) in TransportService.vehicles.indexed) ...[
                  if (i > 0)
                    const Divider(height: 1, color: ExpressStyle.divider),
                  _vehicleRow(v, km),
                ],
              ],
            ),
          ),
          const ExpressLabel('Who pays the fare?'),
          SheetChoiceChips<FarePayer>(
            options: _payers,
            selected: payer,
            labelOf: (p) => p.label,
            onSelected: (p) => setState(() => payer = p),
          ),
          const ExpressLabel('When?'),
          SheetChoiceChips<String>(
            options: TransportService.whenOptions,
            selected: when,
            labelOf: (w) => w,
            onSelected: (w) => setState(() => when = w),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Text(switch (payer) {
              FarePayer.me => 'The fare goes into Khata → Expenses as Transport once delivered.',
              FarePayer.buyer =>
                '${d.to} pays the driver. Nothing goes in your Khata.',
              FarePayer.seller =>
                '${d.from} pays the driver. Nothing goes in your Khata.',
            }, style: const TextStyle(fontSize: 12, color: ExpressStyle.muted)),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(
              'Fares and distances are estimates for now.',
              style: TextStyle(fontSize: 12, color: ExpressStyle.muted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _vehicleRow(TransportVehicle v, double km) {
    final fits = v.capacityKg >= d.kg;
    final selected = fits && vehicleKey == v.key;
    return Opacity(
      opacity: fits ? 1 : 0.45,
      child: Material(
        color: selected ? ExpressStyle.selectedBg : Colors.white,
        child: InkWell(
          onTap: () => fits
              ? () {
                  ExpressSounds.instance.play(ExpressSounds.forVehicle(v.key));
                  setState(() => vehicleKey = v.key);
                }()
              : _say('${v.short} is too small for ${formatKg(d.kg)}.'),
          child: Container(
            decoration: selected
                ? BoxDecoration(
                    border: Border.all(color: ExpressStyle.green, width: 1.5),
                  )
                : null,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3EEE7),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: ExpressIcon(ExpressIcon.forVehicle(v.key), size: 24),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        v.name,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Up to ${formatKg(v.capacityKg)} · '
                        '${fits ? '${v.etaMinutes} min away' : 'too small for this load'}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: ExpressStyle.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  fits ? formatRupees(TransportService.fareFor(v, km)) : '—',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Trip

class ExpressTripPage extends StatefulWidget {
  final String tripId;
  final bool justBooked;

  const ExpressTripPage({
    super.key,
    required this.tripId,
    this.justBooked = false,
  });

  @override
  State<ExpressTripPage> createState() => _ExpressTripPageState();
}

class _ExpressTripPageState extends State<ExpressTripPage> {
  final service = TransportService.instance;

  @override
  void initState() {
    super.initState();
    if (widget.justBooked) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final t = service.tripById(widget.tripId);
        if (t == null || !mounted) return;
        _say(
          '${t.tripNumber} booked · ${formatRupees(t.fare)} · finding a driver',
        );
      });
    }
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void _next(TransportTrip t) {
    final updated = service.advance(t.id);
    setState(() {});
    if (updated.isDelivered) {
      _say(
        updated.payer == FarePayer.me
            ? 'Delivered · ${formatRupees(updated.fare)} added to Khata → Expenses'
            : 'Delivered to ${updated.to} · ${updated.payer.label.toLowerCase()}',
      );
    }
  }

  Future<void> _cancel(TransportTrip t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this trip?'),
        content: Text(
          t.orderRef == null
              ? 'No charge before loading.'
              : 'No charge before loading. ${t.orderRef} goes back to Orders to move.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep trip'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: ExpressStyle.red),
            child: const Text('Cancel trip'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      service.cancel(t.id);
      Navigator.pop(context);
    } on StateError catch (e) {
      _say(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = service.tripById(widget.tripId);
    if (t == null) {
      return const Scaffold(body: Center(child: Text('Trip not found.')));
    }
    final v = TransportService.vehicleByKey(t.vehicleKey);
    final step = t.step.index;
    final n = int.tryParse(t.id.replaceAll(RegExp(r'\D'), '')) ?? 1;
    final eta = switch (t.step) {
      TripStep.finding => 'Finding a driver',
      TripStep.driverComing => 'Reaching ${t.from} in 12 min',
      TripStep.loaded => 'Loading at ${t.from}',
      TripStep.onRoad => 'Reaching ${t.to} in 25 min',
      TripStep.delivered => 'Delivered',
    };
    final steps = [
      ('Looking for a driver', '${formatShortDate(t.bookedAt)} · ${t.when}'),
      (
        'Driver on the way to ${t.from}',
        step >= 1 ? 'Pickup OTP ${1000 + (n * 37) % 9000}' : '',
      ),
      (
        'Loaded at ${t.from}',
        'Weight checked: ${t.approxKg ? 'about ' : ''}${formatKg(t.kg)}',
      ),
      ('On the road', '${t.km.round()} km'),
      ('Delivered to ${t.to}', '${t.to} signs for it · photo proof'),
    ];

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: Text(t.tripNumber),
        backgroundColor: SheetStyle.background,
      ),
      bottomNavigationBar: t.isDelivered
          ? null
          : ExpressBottomButton(
              label: 'Next step (demo)',
              onPressed: () => _next(t),
              secondaryLabel: step < TripStep.loaded.index
                  ? 'Cancel trip'
                  : null,
              onSecondary: () => _cancel(t),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          _map(step, eta, t),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: ExpressStyle.card(),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: const Color(0xFFE3EEE7),
                  child: Text(
                    t.driver.split(' ').map((s) => s[0]).join(),
                    style: const TextStyle(
                      color: ExpressStyle.green,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        step == 0 ? 'Finding a driver…' : t.driver,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${v.short} · TR01 AB ${4400 + n} · ★ 4.8',
                        style: const TextStyle(
                          fontSize: 12,
                          color: ExpressStyle.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton.outlined(
                  tooltip: 'Call driver',
                  onPressed: () => _say(
                    step == 0
                        ? 'No driver yet'
                        : 'Calling ${t.driver} comes later',
                  ),
                  icon: const Icon(
                    Icons.call_outlined,
                    color: ExpressStyle.green,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: ExpressStyle.card(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${t.what} → ${t.to}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      formatRupees(t.fare),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${t.orderRef == null ? '' : '${t.orderRef} · '}${t.payer.label}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: ExpressStyle.muted,
                  ),
                ),
                const SizedBox(height: 6),
                for (final (i, s) in steps.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          margin: const EdgeInsets.only(top: 3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < step || t.isDelivered
                                ? ExpressStyle.green
                                : i == step
                                ? ExpressStyle.orange
                                : const Color(0xFFD5DDD7),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.$1,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: i <= step
                                      ? ExpressStyle.ink
                                      : const Color(0xFF9AA39C),
                                ),
                              ),
                              if (s.$2.isNotEmpty)
                                Text(
                                  s.$2,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: ExpressStyle.muted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              !t.isDelivered
                  ? 'For now, tap "Next step" to move the trip along, as the driver would.'
                  : t.isMyExpense
                  ? 'Done. The fare is in Khata → Expenses as Transport.'
                  : 'Done. ${t.payer.label}, so nothing went into your Khata.',
              style: const TextStyle(fontSize: 12, color: ExpressStyle.muted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _map(int step, String eta, TransportTrip t) {
    const spots = [
      Offset(0.06, 0.70),
      Offset(0.25, 0.57),
      Offset(0.42, 0.44),
      Offset(0.67, 0.28),
      Offset(0.90, 0.09),
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 150,
        child: LayoutBuilder(
          builder: (context, box) {
            final at = spots[step];
            return Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _RoutePainter())),
                Positioned(
                  left: at.dx * box.maxWidth,
                  top: at.dy * box.maxHeight,
                  child: Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: ExpressStyle.green, width: 2),
                    ),
                    child: ExpressIcon(
                      ExpressIcon.forVehicle(t.vehicleKey),
                      size: 18,
                    ),
                  ),
                ),
                Positioned(left: 10, top: 10, child: _mapChip(eta, bold: true)),
                Positioned(left: 10, bottom: 8, child: _mapChip(t.from)),
                Positioned(right: 10, top: 40, child: _mapChip(t.to)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _mapChip(String text, {bool bold = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: bold ? 12 : 11,
        fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
      ),
    ),
  );
}

/// A sample map: two roads and the dashed route.
class _RoutePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFDCE8DF),
    );
    final road = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8;
    canvas.drawPath(
      Path()
        ..moveTo(0, h * 0.33)
        ..cubicTo(w * 0.33, h * 0.27, w * 0.56, h * 0.67, w, h * 0.47),
      road,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.25, 0)
        ..cubicTo(w * 0.28, h * 0.47, w * 0.17, h * 0.73, w * 0.34, h),
      road..strokeWidth = 6,
    );
    final route = Path()
      ..moveTo(w * 0.08, h * 0.8)
      ..cubicTo(w * 0.31, h * 0.67, w * 0.47, h * 0.4, w * 0.7, h * 0.37)
      ..cubicTo(w * 0.85, h * 0.33, w * 0.93, h * 0.2, w * 0.95, h * 0.15);
    final dash = Paint()
      ..color = ExpressStyle.green
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final m in route.computeMetrics()) {
      for (double d = 0; d < m.length; d += 11) {
        canvas.drawPath(m.extractPath(d, d + 6), dash);
      }
    }
    canvas.drawCircle(
      Offset(w * 0.08, h * 0.8),
      7,
      Paint()..color = ExpressStyle.green,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(w * 0.95, h * 0.15),
          width: 14,
          height: 14,
        ),
        const Radius.circular(3),
      ),
      Paint()..color = ExpressStyle.red,
    );
  }

  @override
  bool shouldRepaint(_RoutePainter old) => false;
}
