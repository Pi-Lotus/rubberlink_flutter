import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/purchase.dart';
import '../../models/sale.dart';
import '../../services/purchase_service.dart';
import '../../services/sales_service.dart';
import '../../widgets/sheet_widgets.dart';
import 'purchase_slip_page.dart';
import 'sale_slip_page.dart';

enum PartyKind { buyer, seller }

/// Buyers and sellers, gathered from Sales and Purchases. You'll get and
/// You'll give on top, a Buyers / Sellers switch, then one card per party:
/// name with the latest deal date, and what's owed or Settled on the right.
/// Tappers live in My Tappers.
class PartiesPage extends StatefulWidget {
  const PartiesPage({super.key});

  @override
  State<PartiesPage> createState() => _PartiesPageState();
}

/// One party in the list.
class _Party {
  final PartyKind kind;
  final String name;

  /// What's owed, either way; 0 when settled.
  final double owed;

  /// Date of the latest sale to them or purchase from them.
  final DateTime? last;

  const _Party({
    required this.kind,
    required this.name,
    required this.owed,
    required this.last,
  });

  bool get settled => owed < 0.5;
}

class _PartiesPageState extends State<PartiesPage> {
  static const Color green = Color(0xFF1F6B45);
  static const Color red = Color(0xFFB5473A);
  static const Color muted = Color(0xFF5D6A61);
  static const Color line = Color(0xFFE5EAE6);

  PartyKind side = PartyKind.buyer;

  List<_Party> _buyers() => [
    for (final name in SalesService.instance.buyers)
      () {
        final list = SalesService.instance.sales
            .where((s) => s.buyer == name)
            .toList();
        return _Party(
          kind: PartyKind.buyer,
          name: name,
          owed: list.fold<double>(0, (t, s) => t + s.due),
          last: list.isEmpty
              ? null
              : list.map((s) => s.date).reduce((a, b) => a.isAfter(b) ? a : b),
        );
      }(),
  ];

  List<_Party> _sellers() => [
    for (final name in PurchaseService.instance.sellers)
      () {
        final list = PurchaseService.instance.purchases
            .where((p) => p.seller == name)
            .toList();
        return _Party(
          kind: PartyKind.seller,
          name: name,
          owed: list.fold<double>(0, (t, p) => t + p.owed),
          last: list.isEmpty
              ? null
              : list.map((p) => p.date).reduce((a, b) => a.isAfter(b) ? a : b),
        );
      }(),
  ];

  Future<void> _open(_Party p) async {
    final page = PartyPage(name: p.name, kind: p.kind);
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Owing first, then the latest deal first.
    int order(_Party a, _Party b) {
      if (a.settled != b.settled) return a.settled ? 1 : -1;
      final la = a.last, lb = b.last;
      if (la == null || lb == null) return a.name.compareTo(b.name);
      return lb.compareTo(la);
    }

    final list = (side == PartyKind.buyer ? _buyers() : _sellers())
      ..sort(order);

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Parties'),
        backgroundColor: SheetStyle.background,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: _total(
                  "You'll get",
                  SalesService.instance.totalDue,
                  green,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _total(
                  "You'll give",
                  PurchaseService.instance.totalOwed,
                  red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SheetSegment<PartyKind>(
            key: const Key('parties-side'),
            options: PartyKind.values,
            selected: side,
            labelOf: (k) => k == PartyKind.buyer ? 'Buyers' : 'Sellers',
            onSelected: (k) => setState(() => side = k),
          ),
          if (list.isEmpty)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: line),
              ),
              child: Text(
                side == PartyKind.buyer
                    ? 'No buyers yet.\nThey appear here once you record a sale.'
                    : 'No sellers yet.\nThey appear here once you add a purchase.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: muted),
              ),
            ),
          for (final p in list) _card(p),
        ],
      ),
    );
  }

  Widget _total(String label, double amount, Color color) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, color: muted)),
        const SizedBox(height: 2),
        Text(
          formatRupees(amount),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    ),
  );

  Widget _card(_Party p) {
    final color = switch (p.kind) {
      PartyKind.buyer => green,
      PartyKind.seller => const Color(0xFF7A4FA3),
    };
    final initials = p.name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && RegExp(r'[A-Za-z]').hasMatch(w[0]))
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();

    return Container(
      margin: const EdgeInsets.only(top: 8),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _open(p),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Text(
                    initials,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (p.settled)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF2EF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Settled',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6B756F),
                      ),
                    ),
                  )
                else
                  Text(
                    formatRupees(p.owed),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: p.kind == PartyKind.buyer ? green : red,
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

/// One buyer or seller: balance, then every sale or purchase with them.
class PartyPage extends StatefulWidget {
  final String name;
  final PartyKind kind;

  const PartyPage({super.key, required this.name, required this.kind});

  @override
  State<PartyPage> createState() => _PartyPageState();
}

class _PartyPageState extends State<PartyPage> {
  static const Color green = Color(0xFF1F6B45);
  static const Color red = Color(0xFFB5473A);
  static const Color orange = Color(0xFFB87512);
  static const Color muted = Color(0xFF5D6A61);
  static const Color line = Color(0xFFE5EAE6);

  Future<void> _push(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final buyer = widget.kind == PartyKind.buyer;
    final sales = buyer
        ? (SalesService.instance.sales
              .where((s) => s.buyer == widget.name)
              .toList()
            ..sort((a, b) => b.date.compareTo(a.date)))
        : <Sale>[];
    final purchases = buyer
        ? <Purchase>[]
        : (PurchaseService.instance.purchases
              .where((p) => p.seller == widget.name)
              .toList()
            ..sort((a, b) => b.date.compareTo(a.date)));

    final balance = buyer
        ? sales.fold<double>(0, (t, s) => t + s.due)
        : purchases.fold<double>(0, (t, p) => t + p.owed);

    // One row per sale or purchase: its number, then what's still owed with
    // a dated label, or Paid.
    final rows = <_EntryRow>[
      for (final s in sales)
        _EntryRow(
          number: s.saleNumber,
          paid: s.isPaid,
          amount: formatRupees(s.due),
          amountColor: green,
          label: s.isOverdue(now)
              ? 'Overdue since ${formatShortDate(s.dueDate)}'
              : 'Due ${formatShortDate(s.dueDate)}',
          labelColor: s.isOverdue(now) ? red : orange,
          open: () => _push(SaleSlipPage(saleId: s.id)),
        ),
      for (final p in purchases)
        _EntryRow(
          number: p.purchaseNumber,
          paid: p.isPaid,
          amount: formatRupees(p.owed),
          amountColor: red,
          label: p.isOverdue(now)
              ? 'Owe · late since ${formatShortDate(p.dueDate)}'
              : 'Owe by ${formatShortDate(p.dueDate)}',
          labelColor: p.isOverdue(now) ? red : orange,
          open: () => _push(PurchaseSlipPage(purchaseId: p.id)),
        ),
    ];

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: Text(widget.name),
        backgroundColor: SheetStyle.background,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  buyer ? "Buyer · You'll get" : "Seller · You'll give",
                  style: const TextStyle(fontSize: 13, color: muted),
                ),
                const SizedBox(height: 2),
                Text(
                  balance > 0.5 ? formatRupees(balance) : 'Settled',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: balance < 0.5 || buyer ? green : red,
                  ),
                ),
              ],
            ),
          ),
          const SheetSection('All entries'),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: line),
            ),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: Color(0xFFF0F3F1)),
                  _row(rows[i]),
                ],
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 10, 4, 0),
            child: Text(
              'Tap an entry to open its slip and record money.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(_EntryRow r) => InkWell(
    onTap: r.open,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              r.number,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          if (r.paid)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFEEF2EF),
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                'Paid',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6B756F),
                ),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  r.amount,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: r.amountColor,
                  ),
                ),
                Text(
                  r.label,
                  style: TextStyle(fontSize: 12, color: r.labelColor),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}

/// One entry on a party's page.
class _EntryRow {
  final String number;
  final bool paid;
  final String amount;
  final Color amountColor;
  final String label;
  final Color labelColor;
  final VoidCallback open;

  const _EntryRow({
    required this.number,
    required this.paid,
    required this.amount,
    required this.amountColor,
    required this.label,
    required this.labelColor,
    required this.open,
  });
}
