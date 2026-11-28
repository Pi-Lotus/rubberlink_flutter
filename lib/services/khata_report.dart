import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/formatters.dart';
import 'cashbook_service.dart';
import 'expense_service.dart';
import 'pdf_brand.dart';
import 'pdf_fonts.dart';
import 'purchase_service.dart';
import 'sales_service.dart';
import 'tapper_service.dart';
import 'transport_service.dart';

/// Builds the Khata PDF report for [from]..[to] (whole days, inclusive).
///
/// Uses Roboto so amounts show ₹; "Rs" only if the font can't load.
Future<Uint8List> buildKhataReport({
  required DateTime from,
  required DateTime to,
  bool summary = true,
  bool sales = true,
  bool purchases = true,
  bool expenses = true,
  bool cashbook = true,
}) async {
  final theme = await PdfFonts.theme();
  final rupee = PdfFonts.rupee;
  final start = DateTime(from.year, from.month, from.day);
  final end = DateTime(to.year, to.month, to.day);
  bool inRange(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  String rs(double v) =>
      '${v < 0 ? '-' : ''}${formatRupees(v.abs()).replaceFirst('₹', rupee)}';
  String period() => start == end
      ? formatDate(start)
      : '${formatDate(start)} to ${formatDate(end)}';

  final now = DateTime.now();
  final saleList =
      SalesService.instance.sales.where((s) => inRange(s.date)).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
  // Money paid to tappers: wages, advances and bonuses.
  final wages =
      TapperService.instance
          .allPayments()
          .where((w) => inRange(w.$1.date))
          .toList()
        ..sort((a, b) => a.$1.date.compareTo(b.$1.date));

  final salesTotal = saleList.fold<double>(0, (t, s) => t + s.net);
  final purchaseList =
      PurchaseService.instance.purchases.where((p) => inRange(p.date)).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
  final purchasesTotal = purchaseList.fold<double>(0, (t, p) => t + p.amount);
  final transport =
      TransportService.instance.transportExpenses
          .where((t) => inRange(t.deliveredAt!))
          .toList()
        ..sort((a, b) => a.deliveredAt!.compareTo(b.deliveredAt!));
  final other =
      ExpenseService.instance.expenses.where((e) => inRange(e.date)).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
  final expensesTotal =
      wages.fold<double>(0, (t, w) => t + w.$1.amount) +
      other.fold<double>(0, (t, x) => t + x.amount) +
      transport.fold<double>(0, (t, x) => t + x.fare);

  // Cashbook: money in hand before the period, then every movement in it.
  final cashOpening = CashbookService.instance.balanceBefore(start);
  final cashList = CashbookService.instance
      .entries()
      .where((e) => inRange(e.date))
      .toList();
  final cashIn = cashList
      .where((e) => e.isIn)
      .fold<double>(0, (t, e) => t + e.amount);
  final cashOut = cashList
      .where((e) => !e.isIn)
      .fold<double>(0, (t, e) => t - e.amount);

  String rate(double v) =>
      '$rupee${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1)}';

  /// "₹1,200", "₹1,200 (late)" when past its due date, or "-" when paid.
  String due(double left, bool late) =>
      left < 0.5 ? '-' : '${rs(left)}${late ? ' (late)' : ''}';

  const muted = PdfColor.fromInt(0xFF5D6A61);
  const green = PdfColor.fromInt(0xFF1F6B45);
  const red = PdfColor.fromInt(0xFFB5473A);
  const lineColor = PdfColor.fromInt(0xFFE5EAE6);

  pw.Widget heading(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 18, bottom: 6),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
    ),
  );

  pw.Widget sumRow(String k, String v, {bool bold = false, PdfColor? color}) =>
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 5),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: lineColor)),
        ),
        child: pw.Row(
          children: [
            pw.Expanded(
              child: pw.Text(
                k,
                style: pw.TextStyle(
                  fontWeight: bold ? pw.FontWeight.bold : null,
                ),
              ),
            ),
            pw.Text(
              v,
              style: pw.TextStyle(
                fontWeight: bold ? pw.FontWeight.bold : null,
                color: color,
              ),
            ),
          ],
        ),
      );

  /// Same widths for Sales and Purchases, so their columns line up:
  /// Date, No., Buyer/Seller, Product, kg, Rate, Amount, Due.
  const tradeWidths = <int, pw.TableColumnWidth>{
    0: pw.FlexColumnWidth(1.1),
    1: pw.FlexColumnWidth(1.1),
    2: pw.FlexColumnWidth(2.4),
    3: pw.FlexColumnWidth(1.4),
    4: pw.FlexColumnWidth(0.8),
    5: pw.FlexColumnWidth(0.9),
    6: pw.FlexColumnWidth(1.3),
    7: pw.FlexColumnWidth(1.8),
  };

  /// Total row for Sales or Purchases: kg, amount and what's still due.
  List<String> tradeTotal(double kg, double amount, double dueSum) => [
    '',
    '',
    'Total',
    '',
    formatKg(kg).replaceAll(' kg', ''),
    '',
    rs(amount),
    dueSum < 0.5 ? '-' : rs(dueSum),
  ];

  pw.Widget table(
    List<String> headers,
    List<List<String>> rows, {
    required int amountCol,
    Set<int> alsoRight = const {},
    Map<int, pw.TableColumnWidth>? widths,
    List<String>? total,
  }) {
    // Numbers on the right, everything else (headings too) on the left.
    final rightCols = {amountCol, ...alsoRight};
    final right = {
      for (var c = 0; c < headers.length; c++)
        c: rightCols.contains(c)
            ? pw.Alignment.centerRight
            : pw.Alignment.centerLeft,
    };
    if (rows.isEmpty) {
      return pw.Text(
        'Nothing in this period.',
        style: const pw.TextStyle(color: muted),
      );
    }
    // The total row, when given, goes last: bold, with a dark line above.
    final data = [...rows, ?total];
    bool isTotal(int rowNum) => total != null && rowNum == data.length;
    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: data,
      border: null,
      textStyleBuilder: (col, cell, rowNum) => isTotal(rowNum)
          ? pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)
          : null,
      cellDecoration: (col, cell, rowNum) => isTotal(rowNum)
          ? const pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(color: PdfColor.fromInt(0xFF1D2420)),
              ),
            )
          : const pw.BoxDecoration(),
      headerStyle: pw.TextStyle(
        fontSize: 9,
        fontWeight: pw.FontWeight.bold,
        color: muted,
      ),
      cellStyle: const pw.TextStyle(fontSize: 9),
      headerDecoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: lineColor)),
      ),
      rowDecoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: lineColor, width: 0.5)),
      ),
      cellAlignments: right,
      headerAlignments: right,
      columnWidths: widths,
      cellPadding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 3),
    );
  }

  final doc = pw.Document(
    title: 'RubberLink Khata report',
    author: 'RubberLink',
    theme: theme,
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      // The RubberLink header on every page.
      header: (ctx) =>
          rubberLinkHeader(title: 'Khata report', subtitle: period()),
      footer: (ctx) => pw.Row(
        children: [
          pw.Text(
            'Made on ${formatDate(now)}',
            style: const pw.TextStyle(fontSize: 8, color: muted),
          ),
          pw.Spacer(),
          pw.Text(
            'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: muted),
          ),
        ],
      ),
      build: (ctx) => [
        if (summary) ...[
          heading('Summary'),
          sumRow('Sales', rs(salesTotal)),
          sumRow('Purchases', rs(purchasesTotal)),
          sumRow('Expenses', rs(expensesTotal)),
          pw.SizedBox(height: 6),
          sumRow("You'll get (all time)", rs(SalesService.instance.totalDue)),
          sumRow(
            "You'll give (all time)",
            rs(PurchaseService.instance.totalOwed),
          ),
        ],

        if (sales) ...[
          heading('Sales'),
          table(
            ['Date', 'No.', 'Buyer', 'Product', 'kg', 'Rate', 'Amount', 'Due'],
            [
              for (final s in saleList)
                [
                  formatShortDate(s.date),
                  s.saleNumber,
                  s.buyer,
                  s.productType,
                  formatKg(s.kg).replaceAll(' kg', ''),
                  rate(s.rate),
                  rs(s.net),
                  due(s.due, s.isOverdue(now)),
                ],
            ],
            amountCol: 6,
            alsoRight: const {4, 5, 7},
            widths: tradeWidths,
            total: tradeTotal(
              saleList.fold<double>(0, (t, s) => t + s.kg),
              salesTotal,
              saleList.fold<double>(0, (t, s) => t + s.due),
            ),
          ),
        ],

        if (purchases) ...[
          heading('Purchases'),
          table(
            ['Date', 'No.', 'Seller', 'Product', 'kg', 'Rate', 'Amount', 'Due'],
            [
              for (final p in purchaseList)
                [
                  formatShortDate(p.date),
                  p.purchaseNumber,
                  p.seller,
                  p.productType,
                  formatKg(p.kg).replaceAll(' kg', ''),
                  rate(p.rate),
                  rs(p.amount),
                  due(p.owed, p.isOverdue(now)),
                ],
            ],
            amountCol: 6,
            alsoRight: const {4, 5, 7},
            widths: tradeWidths,
            total: tradeTotal(
              purchaseList.fold<double>(0, (t, p) => t + p.kg),
              purchasesTotal,
              purchaseList.fold<double>(0, (t, p) => t + p.owed),
            ),
          ),
        ],

        if (expenses) ...[
          heading('Expenses'),
          table(
            ['Date', 'Item', 'Details', 'Amount'],
            [
              // All expenses in one date order, oldest first.
              for (final (_, row) in <(DateTime, List<String>)>[
                // Details: Wages / Advance / Bonus for tappers.
                for (final (e, t) in wages)
                  (
                    e.date,
                    [
                      formatShortDate(e.date),
                      TapperService.instance.regNoOf(t),
                      e.name,
                      rs(e.amount),
                    ],
                  ),
                for (final e in other)
                  (
                    e.date,
                    [
                      formatShortDate(e.date),
                      e.name,
                      'Farm expense',
                      rs(e.amount),
                    ],
                  ),
                for (final t in transport)
                  (
                    t.bookedAt,
                    [
                      formatShortDate(t.bookedAt),
                      t.tripNumber,
                      'Transport',
                      rs(t.fare),
                    ],
                  ),
              ]..sort((a, b) => a.$1.compareTo(b.$1)))
                row,
            ],
            amountCol: 3,
            total: ['', 'Total', '', rs(expensesTotal)],
          ),
        ],

        // Cashbook on a page of its own: opening, each movement with the
        // running balance, then money in, money out and closing.
        if (cashbook) ...[
          if (summary || sales || purchases || expenses) pw.NewPage(),
          heading('Cashbook'),
          pw.Row(
            children: [
              for (final (k, v, c) in [
                ('Opening', rs(cashOpening), null),
                ('Money in', '+${rs(cashIn)}', green),
                ('Money out', '-${rs(cashOut)}', red),
                (
                  'Closing',
                  rs(cashOpening + cashIn - cashOut),
                  cashOpening + cashIn - cashOut < 0 ? red : green,
                ),
              ])
                pw.Expanded(
                  child: pw.Container(
                    margin: const pw.EdgeInsets.only(right: 6),
                    padding: const pw.EdgeInsets.all(8),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: lineColor),
                      borderRadius: pw.BorderRadius.circular(6),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          k,
                          style: const pw.TextStyle(fontSize: 8, color: muted),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          v,
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: c,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          pw.SizedBox(height: 10),
          if (cashList.isEmpty)
            pw.Text(
              'No money in or out in this period.',
              style: const pw.TextStyle(color: muted),
            )
          else
            table(
              ['Date', 'No. / Item', 'Details', 'In', 'Out', 'Balance'],
              [
                ['', '', 'Opening balance', '', '', rs(cashOpening)],
                ...() {
                  var bal = cashOpening;
                  return [
                    for (final e in cashList)
                      () {
                        bal += e.amount;
                        return [
                          formatShortDate(e.date),
                          e.ref,
                          [
                            e.what,
                            if (e.how case final h? when h.isNotEmpty) h,
                          ].join(' · '),
                          e.isIn ? rs(e.amount) : '',
                          e.isIn ? '' : rs(-e.amount),
                          rs(bal),
                        ];
                      }(),
                  ];
                }(),
              ],
              amountCol: 5,
              alsoRight: const {3, 4},
              widths: const {
                0: pw.FlexColumnWidth(1.1),
                1: pw.FlexColumnWidth(1.4),
                2: pw.FlexColumnWidth(2.6),
                3: pw.FlexColumnWidth(1.3),
                4: pw.FlexColumnWidth(1.3),
                5: pw.FlexColumnWidth(1.4),
              },
              total: [
                '',
                'Total',
                '',
                rs(cashIn),
                rs(cashOut),
                rs(cashOpening + cashIn - cashOut),
              ],
            ),
        ],

        // RubberLink stamp after the last table, on the right. A fixed-size
        // box in a row can't be split, so the stamp moves to the next page
        // whole when it doesn't fit.
        pw.SizedBox(height: 4),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.end,
          children: [
            pw.SizedBox(
              width: 84,
              height: 84,
              child: pw.FittedBox(child: rubberLinkStamp(bottom: 'KHATA')),
            ),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}
