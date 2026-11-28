import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/sale.dart';
import '../../services/sales_service.dart';
import '../../widgets/sheet_widgets.dart';
import 'record_sale_sheet.dart';
import 'sale_slip_page.dart';

enum SalesPeriod { today, last7, last30, thisMonth, custom }

enum SaleFilter { all, overdue, due, paid }

/// Sales book: period chips, one summary card, All/Overdue/Due/Paid, rows.
class SalesBookPage extends StatefulWidget {
  const SalesBookPage({super.key});

  @override
  State<SalesBookPage> createState() => _SalesBookPageState();
}

class _SalesBookPageState extends State<SalesBookPage> {
  static const Color green = Color(0xFF1F6B45);
  static const Color red = Color(0xFFB5473A);
  static const Color orange = Color(0xFFB87512);
  static const Color mutedText = Color(0xFF6B756F);
  static const Color line = Color(0xFFE5EAE6);

  final service = SalesService.instance;

  SalesPeriod period = SalesPeriod.thisMonth;
  SaleFilter filter = SaleFilter.all;
  DateTimeRange? custom;

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  /// Inclusive start and end days of the chosen period.
  (DateTime, DateTime) get _range {
    final t = _today;
    return switch (period) {
      SalesPeriod.today => (t, t),
      SalesPeriod.last7 => (t.subtract(const Duration(days: 6)), t),
      SalesPeriod.last30 => (t.subtract(const Duration(days: 29)), t),
      SalesPeriod.thisMonth => (DateTime(t.year, t.month), t),
      SalesPeriod.custom => (
        custom?.start ?? DateTime(t.year, t.month),
        custom?.end ?? t,
      ),
    };
  }

  bool _inRange(Sale s, (DateTime, DateTime) r) {
    final d = DateTime(s.date.year, s.date.month, s.date.day);
    return !d.isBefore(r.$1) && !d.isAfter(r.$2);
  }

  bool _matches(Sale s) => _matchesFilter(s, filter);

  bool _matchesFilter(Sale s, SaleFilter f) => switch (f) {
    SaleFilter.all => true,
    SaleFilter.overdue => s.isOverdue(DateTime.now()),
    SaleFilter.due => !s.isPaid && !s.isOverdue(DateTime.now()),
    SaleFilter.paid => s.isPaid,
  };

  Future<void> _pickPeriod(SalesPeriod p) async {
    if (p == SalesPeriod.custom) {
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: _today,
        initialDateRange:
            custom ?? DateTimeRange(start: _range.$1, end: _range.$2),
      );
      if (picked == null || !mounted) return;
      setState(() {
        custom = picked;
        period = SalesPeriod.custom;
      });
      return;
    }
    setState(() => period = p);
  }

  Future<void> _record() async {
    final sale = await showRecordSaleSheet(context);
    if (!mounted) return;
    setState(() {
      if (sale != null &&
          period == SalesPeriod.custom &&
          _range.$2.isBefore(_today)) {
        period = SalesPeriod.today;
      }
    });
    if (sale != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${sale.saleNumber} recorded · ${formatRupees(sale.net)}',
          ),
        ),
      );
    }
  }

  Future<void> _open(Sale s) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SaleSlipPage(saleId: s.id)),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final inPeriod = service.sales.where((s) => _inRange(s, range)).toList();
    final now = DateTime.now();
    final shown = inPeriod.where(_matches).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    double sum(Iterable<Sale> list, double Function(Sale) f) =>
        list.fold<double>(0, (t, s) => t + f(s));
    final net = sum(inPeriod, (s) => s.net);
    final due = sum(inPeriod, (s) => s.due);
    final anyLate = inPeriod.any((s) => s.isOverdue(now));

    final counts = {
      for (final f in SaleFilter.values)
        f: inPeriod.where((s) => _matchesFilter(s, f)).length,
    };

    final heroLabel = switch (period) {
      SalesPeriod.today => 'Sales today',
      SalesPeriod.last7 => 'Sales in the last 7 days',
      SalesPeriod.last30 => 'Sales in the last 30 days',
      SalesPeriod.thisMonth => 'Sales this month',
      SalesPeriod.custom =>
        'Sales · ${formatShortDate(range.$1)} – ${formatDate(range.$2)}',
    };

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Sales'),
        backgroundColor: SheetStyle.background,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _record,
        backgroundColor: green,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.add),
        label: const Text(
          'Record sale',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final p in SalesPeriod.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(switch (p) {
                        SalesPeriod.today => 'Today',
                        SalesPeriod.last7 => '7 days',
                        SalesPeriod.last30 => '30 days',
                        SalesPeriod.thisMonth => 'This month',
                        SalesPeriod.custom => 'Custom',
                      }),
                      selected: period == p,
                      showCheckmark: false,
                      onSelected: (_) => _pickPeriod(p),
                      selectedColor: green,
                      backgroundColor: Colors.white,
                      side: BorderSide(color: period == p ? green : line),
                      shape: const StadiumBorder(),
                      labelStyle: TextStyle(
                        fontSize: 13,
                        fontWeight: period == p
                            ? FontWeight.w600
                            : FontWeight.normal,
                        color: period == p
                            ? Colors.white
                            : const Color(0xFF3C4640),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Summary card: always the whole period.
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  heroLabel,
                  style: const TextStyle(fontSize: 13, color: mutedText),
                ),
                const SizedBox(height: 2),
                Text(
                  formatRupees(net),
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                const Divider(height: 1, color: Color(0xFFF0F3F1)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _fig('Sold', formatKg(sum(inPeriod, (s) => s.kg)), null),
                    _fig('Received', formatRupees(net - due), green),
                    _fig(
                      'Still due',
                      due > 0.5 ? formatRupees(due) : 'Nil',
                      due < 0.5
                          ? green
                          : anyLate
                          ? red
                          : orange,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // All · Overdue · Due · Paid
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFE7EDE8),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                for (final f in SaleFilter.values)
                  Expanded(child: _seg(f, counts[f] ?? 0)),
              ],
            ),
          ),
          const SizedBox(height: 10),

          if (shown.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: line),
              ),
              child: Text(
                inPeriod.isEmpty
                    ? 'No sales in this period.\nSales from listings come in when you tap Mark as sold in My Listings.'
                    : 'No sales match this filter.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: mutedText),
              ),
            )
          else ...[
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: line),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < shown.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 1, color: Color(0xFFF0F3F1)),
                    _row(shown[i], now),
                  ],
                ],
              ),
            ),
            if (filter != SaleFilter.all)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${shown.length} ${shown.length == 1 ? 'sale' : 'sales'} ${filter.name}',
                        style: const TextStyle(fontSize: 12, color: mutedText),
                      ),
                    ),
                    Text(
                      filter == SaleFilter.paid
                          ? '${formatRupees(sum(shown, (s) => s.net))} received'
                          : '${formatRupees(sum(shown, (s) => s.due))} '
                                '${filter == SaleFilter.overdue ? 'to collect' : 'coming'}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _filterColor(filter),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Color _filterColor(SaleFilter f) => switch (f) {
    SaleFilter.all => const Color(0xFF1D2420),
    SaleFilter.overdue => red,
    SaleFilter.due => orange,
    SaleFilter.paid => green,
  };

  Widget _fig(String label, String value, Color? color) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: mutedText)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    ),
  );

  Widget _seg(SaleFilter f, int count) {
    final on = filter == f;
    final label = switch (f) {
      SaleFilter.all => 'All',
      SaleFilter.overdue => 'Overdue',
      SaleFilter.due => 'Due',
      SaleFilter.paid => 'Paid',
    };
    return Semantics(
      selected: on,
      button: true,
      child: Material(
        color: on ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        elevation: on ? 1 : 0,
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () => setState(() => filter = f),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Column(
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    color: _filterColor(f),
                  ),
                ),
                Text(
                  '$count',
                  style: TextStyle(fontSize: 11, color: _filterColor(f)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(Sale s, DateTime now) {
    final late = s.isOverdue(now);
    final today = _today;
    final dueDay = DateTime(s.dueDate.year, s.dueDate.month, s.dueDate.day);
    final status = s.isPaid
        ? 'Paid'
        : late
        ? '${formatRupees(s.due)} overdue'
        : s.received > 0.5
        ? '${formatRupees(s.due)} due'
        : dueDay == today
        ? 'Due today'
        : 'Due ${formatShortDate(s.dueDate)}';
    final color = s.isPaid
        ? green
        : late
        ? red
        : orange;

    return InkWell(
      onTap: () => _open(s),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.buyer,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatShortDate(s.date)} · ${s.productType} · ${formatKg(s.kg)}',
                    style: const TextStyle(fontSize: 12, color: mutedText),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatRupees(s.net),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(status, style: TextStyle(fontSize: 12, color: color)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
