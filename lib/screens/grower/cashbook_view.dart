import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../services/cashbook_service.dart';
import '../../widgets/sheet_widgets.dart';
import 'express_booking.dart';
import 'purchase_slip_page.dart';
import 'sale_slip_page.dart';
import 'tapper_detail_page.dart';

enum _CashView { list, calendar }

/// The Khata's Cashbook tab for one [month]: Opening, Money in, Money out
/// and Closing, then the month's movements as a list or a calendar.
class CashbookView extends StatefulWidget {
  final DateTime month;

  /// Called after something that may change the other tabs' numbers.
  final VoidCallback onChanged;

  const CashbookView({super.key, required this.month, required this.onChanged});

  @override
  State<CashbookView> createState() => _CashbookViewState();
}

class _CashbookViewState extends State<CashbookView> {
  static const green = Color(0xFF1F6B45);
  static const red = Color(0xFFB5473A);
  static const ink = Color(0xFF1D2420);
  static const muted = Color(0xFF5D6A61);
  static const line = Color(0xFFE5EAE6);
  static const faint = Color(0xFF8A948D);

  final cash = CashbookService.instance;
  _CashView view = _CashView.calendar;

  /// Day of the month picked on the calendar; null = latest day with money.
  int? pickedDay;

  @override
  void didUpdateWidget(CashbookView old) {
    super.didUpdateWidget(old);
    if (old.month != widget.month) pickedDay = null;
  }

  bool get _isFirstMonth {
    final first = cash.firstMonth(DateTime.now());
    return widget.month.year == first.year && widget.month.month == first.month;
  }

  String _signed(double v) => '${v >= 0 ? '+' : '−'}${formatRupees(v.abs())}';

  Future<void> _open(CashEntry e) async {
    final id = e.id;
    if (id == null) return;
    final page = switch (e.source) {
      CashSource.sale => SaleSlipPage(saleId: id),
      CashSource.purchase => PurchaseSlipPage(purchaseId: id),
      CashSource.tapper => TapperDetailPage(tapperId: id),
      CashSource.transport => ExpressTripPage(tripId: id),
      CashSource.farm => null,
    };
    if (page == null) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    setState(() {});
    widget.onChanged();
  }

  Future<void> _editOpening() async {
    if (!_isFirstMonth) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Carried from last month. Change the first month's opening to fix it.",
          ),
        ),
      );
      return;
    }
    final saved = await showRubberSheet<bool>(
      context,
      _OpeningSheet(month: widget.month),
    );
    if (saved == true && mounted) {
      setState(() {});
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final month = widget.month;
    final list = cash.entriesIn(month);
    final moneyIn = list
        .where((e) => e.isIn)
        .fold<double>(0, (t, e) => t + e.amount);
    final moneyOut = list
        .where((e) => !e.isIn)
        .fold<double>(0, (t, e) => t - e.amount);
    final opening = cash.openingFor(month);
    final closing = opening + moneyIn - moneyOut;
    final first = _isFirstMonth;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _box(
                'Opening',
                formatRupees(opening),
                ink,
                key: const Key('cash-opening'),
                hint: first ? 'Edit' : null,
                onTap: _editOpening,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: _box('Money in', _signed(moneyIn), green)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _box('Money out', _signed(-moneyOut), red)),
            const SizedBox(width: 8),
            Expanded(
              child: _box(
                'Closing',
                formatRupees(closing),
                closing < 0 ? red : green,
                key: const Key('cash-closing'),
                filled: true,
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
          child: Text(
            first
                ? 'Opening balance: tap to change it.'
                : 'Opening = closing of ${_monthName(DateTime(month.year, month.month - 1))}.',
            style: const TextStyle(fontSize: 12, color: muted),
          ),
        ),
        const SizedBox(height: 14),
        SheetSegment<_CashView>(
          key: const Key('cash-view'),
          options: _CashView.values,
          selected: view,
          labelOf: (v) => v == _CashView.list ? 'List' : 'Calendar',
          onSelected: (v) => setState(() => view = v),
        ),
        const SizedBox(height: 10),
        if (view == _CashView.calendar)
          ..._calendar(month, list)
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
            child: Text(
              '${list.length} ${list.length == 1 ? 'entry' : 'entries'}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: muted,
              ),
            ),
          ),
          if (list.isEmpty)
            _note('No money in or out in ${_monthName(month)}.')
          else
            _entries(list.reversed.toList(), showDate: true),
        ],
        const Padding(
          padding: EdgeInsets.fromLTRB(2, 10, 2, 0),
          child: Text(
            'Made from sales payments, purchase payments, tapper payments, '
            'farm expenses and Express fares. Nothing new to type in.',
            style: TextStyle(fontSize: 12, color: muted),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Calendar

  List<Widget> _calendar(DateTime month, List<CashEntry> list) {
    final daysIn = DateTime(month.year, month.month + 1, 0).day;
    final lead = DateTime(month.year, month.month).weekday - 1; // Mon first
    final byDay = <int, List<CashEntry>>{};
    for (final e in list) {
      byDay.putIfAbsent(e.date.day, () => []).add(e);
    }
    final picked =
        pickedDay ??
        (byDay.isEmpty ? 1 : byDay.keys.reduce((a, b) => a > b ? a : b));
    final dayList = (byDay[picked] ?? const <CashEntry>[]).reversed.toList();
    final net = dayList.fold<double>(0, (t, e) => t + e.amount);
    final pickedDate = DateTime(month.year, month.month, picked);

    Widget dot(Color c) => Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
    );

    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (var d = 1; d <= daysIn; d++)
        () {
          final es = byDay[d] ?? const <CashEntry>[];
          final sel = d == picked;
          final hasIn = es.any((e) => e.isIn);
          final hasOut = es.any((e) => !e.isIn);
          return Semantics(
            button: true,
            selected: sel,
            label:
                '$d ${_monthName(month)}'
                '${es.isEmpty ? '' : ', ${es.length} ${es.length == 1 ? 'entry' : 'entries'}'}',
            excludeSemantics: true,
            child: Material(
              key: Key('cash-day-$d'),
              color: sel ? green : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => pickedDay = d),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$d',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: es.isNotEmpty || sel
                            ? FontWeight.w700
                            : FontWeight.w400,
                        color: sel
                            ? Colors.white
                            : es.isEmpty
                            ? faint
                            : ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 6,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (hasIn) dot(sel ? Colors.white : green),
                          if (hasIn && hasOut) const SizedBox(width: 3),
                          if (hasOut) dot(sel ? const Color(0xFFFFC9C2) : red),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }(),
    ];

    return [
      Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: line),
        ),
        child: Column(
          children: [
            Row(
              children: [
                for (final w in const [
                  'Mon',
                  'Tue',
                  'Wed',
                  'Thu',
                  'Fri',
                  'Sat',
                  'Sun',
                ])
                  Expanded(
                    child: Text(
                      w,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 11, color: muted),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 2,
              crossAxisSpacing: 2,
              childAspectRatio: 1.05,
              children: cells,
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                dot(green),
                const SizedBox(width: 4),
                const Text(
                  'Money in',
                  style: TextStyle(fontSize: 11, color: muted),
                ),
                const SizedBox(width: 14),
                dot(red),
                const SizedBox(width: 4),
                const Text(
                  'Money out',
                  style: TextStyle(fontSize: 11, color: muted),
                ),
              ],
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 14, 2, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${formatShortDate(pickedDate)} · ${dayList.length} '
                '${dayList.length == 1 ? 'entry' : 'entries'}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
            ),
            if (dayList.isNotEmpty)
              Text(
                'Net ${_signed(net)}',
                key: const Key('cash-day-net'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: net >= 0 ? green : red,
                ),
              ),
          ],
        ),
      ),
      if (dayList.isEmpty)
        _note('No money in or out on this day.')
      else
        _entries(dayList, showDate: false),
    ];
  }

  // ---------------------------------------------------------------------------
  // Pieces

  Widget _entries(List<CashEntry> list, {required bool showDate}) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: line),
    ),
    child: Column(
      children: [
        for (var i = 0; i < list.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: Color(0xFFEEF2EF)),
          InkWell(
            onTap: list[i].id == null ? null : () => _open(list[i]),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: list[i].isIn
                          ? const Color(0xFFE3EEE7)
                          : const Color(0xFFFCEBEB),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      list[i].isIn ? '+' : '−',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: list[i].isIn ? green : red,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          list[i].ref,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          [
                            if (showDate) formatShortDate(list[i].date),
                            list[i].what,
                            if (list[i].how case final h? when h.isNotEmpty) h,
                          ].join(' · '),
                          style: const TextStyle(fontSize: 12, color: muted),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _signed(list[i].amount),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: list[i].isIn ? green : red,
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

  Widget _box(
    String label,
    String value,
    Color color, {
    Key? key,
    String? hint,
    bool filled = false,
    VoidCallback? onTap,
  }) => Material(
    key: key,
    color: filled ? const Color(0xFFE3EEE7) : Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: filled ? const Color(0xFFE3EEE7) : line),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(fontSize: 12, color: muted),
                  ),
                ),
                if (hint != null)
                  Text(
                    hint,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: green,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _note(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: line),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13, color: muted),
    ),
  );

  static String _monthName(DateTime m) => const [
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
  ][m.month - 1];
}

/// Sets the money in hand when the cashbook starts.
class _OpeningSheet extends StatefulWidget {
  final DateTime month;

  const _OpeningSheet({required this.month});

  @override
  State<_OpeningSheet> createState() => _OpeningSheetState();
}

class _OpeningSheetState extends State<_OpeningSheet> {
  late final TextEditingController amount;
  String? error;

  @override
  void initState() {
    super.initState();
    final v = CashbookService.instance.startBalance;
    amount = TextEditingController(
      text: v == 0
          ? ''
          : v == v.roundToDouble()
          ? v.toStringAsFixed(0)
          : v.toString(),
    );
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  void _save() {
    final text = amount.text.trim().replaceAll(',', '');
    final v = text.isEmpty ? 0.0 : double.tryParse(text);
    if (v == null || v < 0) {
      setState(() => error = 'Enter the amount.');
      return;
    }
    CashbookService.instance.setStartBalance(v);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.month;
    return SheetLayout(
      title: 'Opening balance',
      subtitle:
          'The money you had when the cashbook starts. Set it once; every '
          'later month carries it forward.',
      error: error,
      buttonLabel: 'Save',
      onSave: _save,
      children: [
        SheetTextField(
          key: const Key('cash-opening-amount'),
          label: 'Amount on ${formatDate(DateTime(m.year, m.month))}',
          controller: amount,
          hintText: '0',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
        ),
      ],
    );
  }
}
