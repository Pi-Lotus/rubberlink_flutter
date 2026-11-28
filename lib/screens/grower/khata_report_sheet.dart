import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/formatters.dart';
import '../../services/khata_report.dart';
import '../../widgets/sheet_widgets.dart';

enum _ReportPeriod { thisMonth, viewedMonth, last3Months, custom }

/// Choose the period and sections, then Save PDF or Share.
/// [viewedMonth] is the month open on the Khata page.
Future<void> showKhataReportSheet(BuildContext context, DateTime viewedMonth) {
  return showRubberSheet<void>(
    context,
    KhataReportSheet(viewedMonth: viewedMonth),
  );
}

class KhataReportSheet extends StatefulWidget {
  final DateTime viewedMonth;

  const KhataReportSheet({super.key, required this.viewedMonth});

  @override
  State<KhataReportSheet> createState() => _KhataReportSheetState();
}

class _KhataReportSheetState extends State<KhataReportSheet> {
  _ReportPeriod period = _ReportPeriod.viewedMonth;
  DateTimeRange? custom;
  bool summary = true;
  bool sales = true;
  bool purchases = true;
  bool expenses = true;
  bool cashbook = true;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    // Viewing the current month: "This month" already covers it.
    if (_viewingThisMonth) period = _ReportPeriod.thisMonth;
  }

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool get _viewingThisMonth =>
      widget.viewedMonth.year == _today.year &&
      widget.viewedMonth.month == _today.month;

  /// Inclusive first and last day of the chosen period.
  (DateTime, DateTime) get _range {
    final t = _today;
    final v = widget.viewedMonth;
    return switch (period) {
      _ReportPeriod.thisMonth => (DateTime(t.year, t.month), t),
      _ReportPeriod.viewedMonth => (
        DateTime(v.year, v.month),
        _viewingThisMonth ? t : DateTime(v.year, v.month + 1, 0),
      ),
      _ReportPeriod.last3Months => (DateTime(t.year, t.month - 2), t),
      _ReportPeriod.custom => (
        custom?.start ?? DateTime(t.year, t.month),
        custom?.end ?? t,
      ),
    };
  }

  String _label(_ReportPeriod p) => switch (p) {
    _ReportPeriod.thisMonth => 'This month',
    _ReportPeriod.viewedMonth =>
      '${_months[widget.viewedMonth.month - 1]} ${widget.viewedMonth.year}',
    _ReportPeriod.last3Months => 'Last 3 months',
    _ReportPeriod.custom => 'Custom',
  };

  Future<void> _pick(_ReportPeriod p) async {
    if (p == _ReportPeriod.custom) {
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
        period = p;
      });
      return;
    }
    setState(() => period = p);
  }

  String get _fileName {
    final (from, to) = _range;
    String d(DateTime x) =>
        '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
    return 'RubberLink-Khata-${d(from)}-to-${d(to)}.pdf';
  }

  Future<void> _make({required bool share}) async {
    if (!(summary || sales || purchases || expenses || cashbook)) {
      setState(() => error = 'Tick at least one part to include.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final (from, to) = _range;
      final bytes = await buildKhataReport(
        from: from,
        to: to,
        summary: summary,
        sales: sales,
        purchases: purchases,
        expenses: expenses,
        cashbook: cashbook,
      );
      if (share) {
        await Printing.sharePdf(bytes: bytes, filename: _fileName);
      } else {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: _fileName);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => error = 'Could not make the PDF. Please try again.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (from, to) = _range;
    final options = [
      _ReportPeriod.thisMonth,
      if (!_viewingThisMonth) _ReportPeriod.viewedMonth,
      _ReportPeriod.last3Months,
      _ReportPeriod.custom,
    ];

    Widget check(
      String title,
      String sub,
      bool value,
      ValueChanged<bool> onChanged,
    ) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: CheckboxListTile(
            value: value,
            onChanged: busy
                ? null
                : (v) => setState(() => onChanged(v ?? false)),
            activeColor: SheetStyle.primary,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            title: Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              sub,
              style: const TextStyle(
                fontSize: 12,
                color: SheetStyle.labelColor,
              ),
            ),
          ),
        ),
      );
    }

    return SheetLayout(
      title: 'Khata report (PDF)',
      subtitle: from == to
          ? formatDate(from)
          : '${formatDate(from)} to ${formatDate(to)}',
      error: error,
      buttonLabel: busy ? 'Making PDF…' : 'Save PDF',
      onSave: busy ? null : () => _make(share: false),
      secondaryLabel: 'Share',
      onSecondary: busy ? null : () => _make(share: true),
      children: [
        const SheetSection('Period'),
        SheetChoiceChips<_ReportPeriod>(
          options: options,
          selected: period,
          labelOf: _label,
          onSelected: busy ? null : _pick,
        ),
        const SheetSection('Include'),
        check(
          'Summary',
          "Sales, purchases, expenses, you'll get and give",
          summary,
          (v) => summary = v,
        ),
        check('Sales', 'Every sale with its status', sales, (v) => sales = v),
        check(
          'Purchases',
          'Every purchase with what you still owe',
          purchases,
          (v) => purchases = v,
        ),
        check(
          'Expenses',
          'Tapper wages, transport and other costs',
          expenses,
          (v) => expenses = v,
        ),
        check(
          'Cashbook',
          'Opening, money in and out, closing, on its own page',
          cashbook,
          (v) => cashbook = v,
        ),
      ],
    );
  }
}
