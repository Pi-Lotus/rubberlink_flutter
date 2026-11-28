import 'dart:io';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/formatters.dart';
import '../../models/tapper.dart';
import '../../services/id_proof_store.dart';
import '../../services/tapper_service.dart';
import '../../widgets/sheet_widgets.dart';
import 'tapper_detail_page.dart';

const _green = Color(0xFF1F6B45);
const _muted = Color(0xFF6B756F);
const _label = Color(0xFF5D6A61);
const _orange = Color(0xFFB87512);
const _amberBg = Color(0xFFFBF1E1);
const _line = Color(0xFFE5EAE6);

enum _View { wages, register }

/// My Tappers: everything about the farm's tappers.
///
/// On top, Working / Left / Trees tapped buttons: Working and Left pick
/// who is listed, Trees tapped opens trees by block. Under them a
/// Wages / Register switch. Wages (first) is a record of payments only:
/// what was paid this month and when; tap a tapper for their payments and
/// Pay. Register is who works here; tap for their record.
class MyTappersPage extends StatefulWidget {
  const MyTappersPage({super.key});

  @override
  State<MyTappersPage> createState() => _MyTappersPageState();
}

class _MyTappersPageState extends State<MyTappersPage> {
  final service = TapperService.instance;
  _View view = _View.wages;
  bool showLeft = false;

  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  Future<void> _register() async {
    final t = await showRubberSheet<Tapper>(context, const TapperFormSheet());
    if (!mounted) return;
    setState(() {});
    if (t != null) _open(t);
  }

  Future<void> _open(Tapper t) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TapperRecordPage(tapperId: t.id)),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openPayments(Tapper t) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TapperDetailPage(tapperId: t.id)),
    );
    if (mounted) setState(() {});
  }

  void _showTrees(List<Tapper> working) {
    final total = working.fold<int>(0, (s, t) => s + (t.trees ?? 0));
    final blocks = <String, List<Tapper>>{};
    for (final t in working) {
      final b = (t.block ?? '').trim();
      blocks.putIfAbsent(b.isEmpty ? 'No block added' : b, () => []).add(t);
    }
    final names = blocks.keys.toList()
      ..sort((a, b) {
        if (a == 'No block added') return 1;
        if (b == 'No block added') return -1;
        return a.compareTo(b);
      });
    showRubberSheet<void>(
      context,
      SheetLayout(
        title: 'Trees tapped · $total',
        buttonLabel: 'Close',
        onSave: () => Navigator.pop(context),
        children: [
          const SizedBox(height: 4),
          if (working.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('No working tappers yet.'),
            ),
          for (final name in names) _blockCard(name, blocks[name]!, total),
        ],
      ),
    );
  }

  Widget _blockCard(String name, List<Tapper> list, int total) {
    final sum = list.fold<int>(0, (s, t) => s + (t.trees ?? 0));
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text('$sum', style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            list
                .map((t) => '${t.name.split(' ').first} ${t.trees ?? 0}')
                .join(' · '),
            style: const TextStyle(fontSize: 12, color: _label),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : sum / total,
              minHeight: 6,
              color: _green,
              backgroundColor: const Color(0xFFE1E8E3),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final working = service.working;
    final left = service.leftTappers;
    final shown = (showLeft ? left : working)
      ..sort((a, b) => service.regNoOf(a).compareTo(service.regNoOf(b)));
    final trees = working.fold<int>(0, (s, t) => s + (t.trees ?? 0));

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('My Tappers'),
        backgroundColor: SheetStyle.background,
      ),
      // Only on the Register side; registering isn't about wages.
      floatingActionButton: view != _View.register
          ? null
          : FloatingActionButton.extended(
              onPressed: _register,
              backgroundColor: _green,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
              icon: const Icon(Icons.add),
              label: const Text(
                'Register',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
      body: ListView(
        // Room at the end so the last card isn't hidden behind the button.
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        children: [
          Row(
            children: [
              _stat(
                key: const Key('stat-working'),
                value: '${working.length}',
                label: 'working',
                on: !showLeft,
                onTap: () => setState(() => showLeft = false),
              ),
              const SizedBox(width: 8),
              _stat(
                key: const Key('stat-left'),
                value: '${left.length}',
                label: 'left',
                on: showLeft,
                onTap: () => setState(() => showLeft = true),
              ),
              const SizedBox(width: 8),
              _stat(
                key: const Key('stat-trees'),
                value: trees == 0 ? '—' : '$trees',
                label: 'trees tapped',
                on: false,
                onTap: () => _showTrees(working),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SheetSegment<_View>(
            key: const Key('tappers-view'),
            options: _View.values,
            selected: view,
            labelOf: (v) => v == _View.wages ? 'Wages' : 'Register',
            onSelected: (v) => setState(() => view = v),
          ),
          if (shown.isEmpty)
            _empty(
              showLeft
                  ? 'No one has left. Tappers who leave stay here with their history.'
                  : 'No tappers yet. Tap + Register on the Register side.',
            )
          else if (view == _View.wages)
            ..._wagesView(shown)
          else
            ..._registerView(shown, working),
        ],
      ),
    );
  }

  Widget _empty(String text) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _line),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13, color: _muted),
    ),
  );

  /// A summary box that is also a button: green when chosen, › in the
  /// corner.
  Widget _stat({
    required Key key,
    required String value,
    required String label,
    required bool on,
    required VoidCallback onTap,
  }) => Expanded(
    child: Material(
      key: key,
      color: on ? _green : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: on ? _green : _line, width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              right: 8,
              top: 4,
              child: Text(
                '›',
                style: TextStyle(
                  fontSize: 15,
                  color: on ? const Color(0xFFDDEBE2) : const Color(0xFFA4AEA8),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Center(
                child: Column(
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: on ? Colors.white : const Color(0xFF1D2420),
                      ),
                    ),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        color: on ? const Color(0xFFDDEBE2) : _muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  // Wages: payments only ------------------------------------------------------

  List<Widget> _wagesView(List<Tapper> shown) {
    final now = DateTime.now();
    final monthName = _months[now.month - 1];
    final total = shown.fold<double>(
      0,
      (t, x) => t + service.paidInMonth(x.id, now),
    );
    return [
      Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFE3EEE7),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Paid in $monthName',
                style: const TextStyle(color: _green),
              ),
            ),
            Text(
              formatRupees(total),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: _green,
              ),
            ),
          ],
        ),
      ),
      for (final t in shown) _wagesRow(t, now),
      const Padding(
        padding: EdgeInsets.fromLTRB(2, 10, 2, 0),
        child: Text(
          'Tap a name to see their payments and pay.',
          style: TextStyle(fontSize: 12, color: _muted),
        ),
      ),
    ];
  }

  Widget _wagesRow(Tapper t, DateTime now) {
    final last = service.lastPayment(t.id);
    final month = service.paidInMonth(t.id, now);
    final line = last == null
        ? 'No payments yet'
        : '${formatRupees(month)} in ${_months[now.month - 1].substring(0, 3)} · last ${formatShortDate(last.date)}';
    return _card(
      t,
      onTap: () => _openPayments(t),
      subtitle: line,
      trailing: const Icon(Icons.chevron_right, color: Color(0xFFA4AEA8)),
    );
  }

  // Register ------------------------------------------------------------------

  List<Widget> _registerView(List<Tapper> shown, List<Tapper> working) {
    final incomplete = working.where((t) => t.missing.isNotEmpty).toList();
    return [
      if (!showLeft && incomplete.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          decoration: BoxDecoration(
            color: _amberBg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${incomplete.length} ${incomplete.length == 1 ? 'record needs' : 'records need'} details',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF854F0B),
                ),
              ),
              const Text(
                'Add ID, ID proof or emergency contact to finish them.',
                style: TextStyle(fontSize: 12, color: Color(0xFF854F0B)),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: (working.length - incomplete.length) / working.length,
                  minHeight: 6,
                  color: _orange,
                  backgroundColor: const Color(0xFFF1DDBB),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${working.length - incomplete.length} of ${working.length} records complete',
                style: const TextStyle(fontSize: 11, color: Color(0xFF854F0B)),
              ),
            ],
          ),
        ),
      for (final t in shown) _card(t, onTap: () => _open(t)),
    ];
  }

  /// One tapper card: initials and name, with an optional line under it.
  Widget _card(
    Tapper t, {
    required VoidCallback onTap,
    String? subtitle,
    Widget? trailing,
  }) => Opacity(
    opacity: t.isActive ? 1 : 0.7,
    child: Container(
      margin: const EdgeInsets.only(top: 8),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: _line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                TapperAvatar(name: t.name, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          style: const TextStyle(fontSize: 12, color: _muted),
                        ),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// "2 yrs 8 mo", "3 weeks": how long someone has worked here.
String tenure(DateTime since) {
  final now = DateTime.now();
  final months = (now.year - since.year) * 12 + now.month - since.month;
  if (months >= 12) {
    final y = months ~/ 12;
    final m = months % 12;
    return '$y ${y == 1 ? 'yr' : 'yrs'}${m == 0 ? '' : ' $m mo'}';
  }
  if (months >= 1) return '$months mo';
  final weeks = now.difference(since).inDays ~/ 7;
  return weeks <= 0
      ? 'new this week'
      : '$weeks ${weeks == 1 ? 'week' : 'weeks'}';
}

class TapperAvatar extends StatelessWidget {
  final String name;
  final double size;

  const TapperAvatar({super.key, required this.name, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+'));
    final ini = parts.take(2).map((p) => p.isEmpty ? '' : p[0]).join();
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: const Color(0xFFE3EEE7),
      child: Text(
        ini.toUpperCase(),
        style: TextStyle(
          color: _green,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.34,
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// One tapper's record: Profile · Work · ID proof

class TapperRecordPage extends StatefulWidget {
  final String tapperId;

  const TapperRecordPage({super.key, required this.tapperId});

  @override
  State<TapperRecordPage> createState() => _TapperRecordPageState();
}

class _TapperRecordPageState extends State<TapperRecordPage> {
  final service = TapperService.instance;
  int tab = 0;

  Future<void> _edit(Tapper t) async {
    await showRubberSheet<Tapper>(context, TapperFormSheet(editing: t));
    if (mounted) setState(() {});
  }

  Future<void> _leave(Tapper t) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${t.name} has left?'),
        content: TextField(
          controller: reason,
          decoration: const InputDecoration(
            labelText: 'Reason (optional)',
            hintText: 'Moved to town',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mark as left'),
          ),
        ],
      ),
    );
    if (ok == true) {
      service.markLeft(t.id, on: DateTime.now(), reason: reason.text);
      if (mounted) setState(() {});
    }
    reason.dispose();
  }

  Future<void> _replaceProof(Tapper t) async {
    try {
      final path = await IdProofStore.pick(context);
      if (path == null) return;
      final old = t.idProofPath;
      service.updateTapper(t.copyWith(idProofPath: () => path));
      await IdProofStore.discard(old);
      if (mounted) setState(() {});
    } on StateError catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(err.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = service.tapperById(widget.tapperId);
    if (t == null) {
      return const Scaffold(body: Center(child: Text('Tapper not found.')));
    }
    final rows = switch (tab) {
      0 => [
        ('Father / husband', t.guardian),
        (
          'Date of birth',
          t.birthDate == null ? null : formatDate(t.birthDate!),
        ),
        ('Village', t.village),
        ('Address', t.address),
        ('Phone', t.phone),
        ('Emergency contact', t.emergency),
        ('ID', t.idMasked),
      ],
      1 => [
        ('Status', t.isActive ? 'Working' : 'Left'),
        ('Joined', formatDate(t.addedOn)),
        if (!t.isActive) ('Left on', formatDate(t.leftOn!)),
        if (!t.isActive) ('Reason', t.leftReason ?? '—'),
        ('Block', t.block),
        ('Trees', t.trees?.toString()),
      ],
      _ => [
        ('ID', t.idMasked),
        (
          'ID proof',
          (t.idProofPath ?? '').isEmpty
              ? null
              : IdProofStore.isPdf(t.idProofPath!)
              ? 'PDF ✓'
              : 'Photo ✓',
        ),
      ],
    };
    const notes = [
      'ID numbers stay on this phone and are shown masked.',
      'Change block or trees from Edit.',
      'You can add a photo or PDF of the ID. It stays on this phone.',
    ];

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Tapper record'),
        backgroundColor: SheetStyle.background,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: OutlinedButton.icon(
              onPressed: () => _edit(t),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Edit'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _green,
                backgroundColor: Colors.white,
                side: const BorderSide(color: _green, width: 1.5),
                shape: const StadiumBorder(),
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        children: [
          Row(
            children: [
              TapperAvatar(name: t.name, size: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${service.regNoOf(t)} · ${t.isActive ? 'Working since ${formatShortDate(t.addedOn)}' : 'Left ${formatShortDate(t.leftOn!)}'}',
                      style: const TextStyle(fontSize: 13, color: _muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFE7EDE8),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                for (final (i, l) in const [
                  'Profile',
                  'Work',
                  'ID proof',
                ].indexed)
                  Expanded(
                    child: Material(
                      color: tab == i ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(9),
                        onTap: () => setState(() => tab = i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            l,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: tab == i
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: tab == i ? _green : _label,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _line),
            ),
            child: Column(
              children: [
                for (final (i, r) in rows.indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      border: i == 0
                          ? null
                          : const Border(
                              top: BorderSide(color: Color(0xFFF0F3F1)),
                            ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            r.$1,
                            style: const TextStyle(color: _muted),
                          ),
                        ),
                        Flexible(
                          child: Text(
                            (r.$2 ?? '').isEmpty ? 'Not added' : r.$2!,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontWeight: (r.$2 ?? '').isEmpty
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                              color: (r.$2 ?? '').isEmpty
                                  ? _orange
                                  : const Color(0xFF1D2420),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
            child: Text(
              notes[tab],
              style: const TextStyle(fontSize: 12, color: _muted),
            ),
          ),
          const SizedBox(height: 14),
          if (tab == 2) ...[
            if ((t.idProofPath ?? '').isNotEmpty) ...[
              IdProofPreview(path: t.idProofPath!),
              const SizedBox(height: 10),
            ],
            FilledButton(
              onPressed: () => _replaceProof(t),
              style: FilledButton.styleFrom(
                backgroundColor: _green,
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
              ),
              child: Text(
                (t.idProofPath ?? '').isEmpty
                    ? 'Upload photo or PDF'
                    : 'Replace photo or PDF',
              ),
            ),
          ],
          if (tab == 1)
            OutlinedButton(
              onPressed: t.isActive
                  ? () => _leave(t)
                  : () {
                      service.rejoin(t.id);
                      setState(() {});
                    },
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
              ),
              child: Text(t.isActive ? 'Mark as left' : 'Take back on'),
            ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Register a tapper, or edit their record

class TapperFormSheet extends StatefulWidget {
  final Tapper? editing;

  const TapperFormSheet({super.key, this.editing});

  @override
  State<TapperFormSheet> createState() => _TapperFormSheetState();
}

class _TapperFormSheetState extends State<TapperFormSheet> {
  static const idTypes = ['Aadhaar', 'Voter ID'];

  late final Tapper? e = widget.editing;
  late final name = TextEditingController(text: e?.name);
  late final phone = TextEditingController(text: e?.phone);
  late final guardian = TextEditingController(text: e?.guardian);
  late final village = TextEditingController(text: e?.village);
  late final address = TextEditingController(text: e?.address);
  late final idNumber = TextEditingController(text: e?.idNumber);
  late final emergency = TextEditingController(text: e?.emergency);
  late final block = TextEditingController(text: e?.block);
  late final trees = TextEditingController(text: e?.trees?.toString());
  late String idType = idTypes.contains(e?.idType) ? e!.idType! : idTypes.first;
  late String? idProof = e?.idProofPath;
  late DateTime joined = e?.addedOn ?? DateTime.now();
  bool kept = false;
  String? error;

  Future<void> _pickProof() async {
    try {
      final path = await IdProofStore.pick(context);
      if (path == null || !mounted) return;
      // Drop a file picked earlier in this sheet but not kept.
      if (idProof != e?.idProofPath) await IdProofStore.discard(idProof);
      setState(() => idProof = path);
    } on StateError catch (err) {
      if (mounted) setState(() => error = err.message);
    }
  }

  @override
  void dispose() {
    // Sheet closed without saving: forget the newly picked file.
    if (!kept && idProof != e?.idProofPath) IdProofStore.discard(idProof);
    for (final c in [
      name,
      phone,
      guardian,
      village,
      address,
      idNumber,
      emergency,
      block,
      trees,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _t(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  Tapper _fill(Tapper t) => t.copyWith(
    phone: () => _t(phone),
    guardian: () => _t(guardian),
    village: () => _t(village),
    address: () => _t(address),
    idType: () => _t(idNumber) == null ? null : idType,
    idNumber: () => _t(idNumber),
    emergency: () => _t(emergency),
    block: () => _t(block),
    trees: () => int.tryParse(trees.text.trim()),
    idProofPath: () => idProof,
    addedOn: joined,
  );

  Future<void> _pickJoined() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: joined.isAfter(now) ? now : joined,
      firstDate: DateTime(1980),
      lastDate: now,
      helpText: 'Joining date',
    );
    if (picked != null && mounted) setState(() => joined = picked);
  }

  Widget _joinedBox() => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: SheetFieldBox(
      label: 'Joining date',
      onTap: _pickJoined,
      child: Row(
        children: [
          const Icon(Icons.event, size: 20, color: _green),
          const SizedBox(width: 8),
          Expanded(child: Text(formatDate(joined))),
          const Text('Change', style: TextStyle(color: _green)),
        ],
      ),
    ),
  );

  void _save() {
    final service = TapperService.instance;
    // ID proof is optional: it can be added later from Edit.
    try {
      final saved = e == null
          ? service.addTapper(
              name: name.text,
              phone: phone.text,
              details: _fill,
            )
          : service.updateTapper(_fill(e!).copyWith(name: name.text));
      kept = true;
      if (e != null && e!.idProofPath != idProof) {
        IdProofStore.discard(e!.idProofPath);
      }
      Navigator.pop(context, saved);
    } on StateError catch (err) {
      setState(() => error = err.message);
    }
  }

  Widget _field(
    String label,
    TextEditingController c, {
    String? hint,
    TextInputType? type,
    String? suffix,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: SheetTextField(
      label: label,
      controller: c,
      hintText: hint,
      keyboardType: type,
      suffixText: suffix,
      textCapitalization: type == null
          ? TextCapitalization.words
          : TextCapitalization.none,
    ),
  );

  Widget _proofBox() {
    final has = (idProof ?? '').isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SheetFieldBox(
        label: 'ID proof: photo or PDF (optional)',
        onTap: _pickProof,
        child: Row(
          children: [
            Icon(
              !has
                  ? Icons.upload_file
                  : IdProofStore.isPdf(idProof!)
                  ? Icons.picture_as_pdf
                  : Icons.image,
              size: 20,
              color: has ? _green : SheetStyle.labelColor,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                !has
                    ? 'Tap to upload'
                    : IdProofStore.isPdf(idProof!)
                    ? 'PDF added ✓ · tap to change'
                    : 'Photo added ✓ · tap to change',
                style: TextStyle(color: has ? _green : SheetStyle.labelColor),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = TapperService.instance;
    return SheetLayout(
      title: e == null ? 'Register a tapper' : 'Edit record',
      subtitle: e == null
          ? 'Will be ${service.nextRegNo}. Only the name is needed.'
          : service.regNoOf(e!),
      error: error,
      buttonLabel: e == null ? 'Register' : 'Save',
      onSave: _save,
      children: [
        const SheetSection('Who'),
        _field('Name', name, hint: 'Sanjay Debbarma'),
        _field('Father / husband (optional)', guardian),
        _field('Village', village, hint: 'Mohanpur'),
        _field('Address (optional)', address),
        const SheetSection('Contact'),
        _field('Phone', phone, type: TextInputType.phone),
        _field(
          'Emergency contact',
          emergency,
          hint: 'Rina (wife) · 97xxx xxxxx',
        ),
        const SheetSection('ID'),
        SheetChoiceChips<String>(
          options: idTypes,
          selected: idType,
          labelOf: (s) => s,
          onSelected: (s) => setState(() => idType = s),
        ),
        const SizedBox(height: 10),
        _field(
          'ID number (kept on this phone, shown masked)',
          idNumber,
          type: TextInputType.text,
        ),
        _proofBox(),
        const SheetSection('Work'),
        _joinedBox(),
        _field('Block', block, hint: 'Block A · hill'),
        _field('Trees', trees, type: TextInputType.number),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// ID proof: a thumbnail on the record, full view on tap

class IdProofPreview extends StatelessWidget {
  final String path;

  const IdProofPreview({super.key, required this.path});

  @override
  Widget build(BuildContext context) {
    final pdf = IdProofStore.isPdf(path);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: _line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => IdProofViewPage(path: path)),
        ),
        child: pdf
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.picture_as_pdf, color: _green, size: 32),
                    SizedBox(width: 12),
                    Expanded(child: Text('ID proof (PDF)')),
                    Text('View', style: TextStyle(color: _green)),
                  ],
                ),
              )
            : SizedBox(
                height: 180,
                width: double.infinity,
                child: Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Center(
                    child: Text(
                      'File not found. Upload it again.',
                      style: TextStyle(color: _orange),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class IdProofViewPage extends StatelessWidget {
  final String path;

  const IdProofViewPage({super.key, required this.path});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ID proof')),
      body: IdProofStore.isPdf(path)
          ? PdfPreview(
              build: (_) => File(path).readAsBytes(),
              canChangeOrientation: false,
              canChangePageFormat: false,
              canDebug: false,
              pdfFileName: 'id_proof.pdf',
            )
          : InteractiveViewer(
              maxScale: 5,
              child: Center(child: Image.file(File(path))),
            ),
    );
  }
}
