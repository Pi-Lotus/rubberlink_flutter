import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/expense.dart';
import '../../models/purchase.dart';
import '../../models/sale.dart';
import '../../models/tapper.dart';
import '../../models/transport_trip.dart';
import '../../services/cashbook_service.dart';
import '../../services/expense_service.dart';
import '../../services/purchase_service.dart';
import '../../services/sales_service.dart';
import '../../services/tapper_service.dart';
import '../../services/transport_service.dart';
import '../../widgets/sheet_widgets.dart';
import '../../widgets/square_tile.dart';
import 'add_expense_sheet.dart';
import 'add_purchase_sheet.dart';
import 'cashbook_view.dart';
import 'express_booking.dart';
import 'khata_report_sheet.dart';
import 'my_tappers_page.dart';
import 'purchase_slip_page.dart';
import 'record_sale_sheet.dart';
import 'sale_slip_page.dart';

enum KhataTab { sales, purchases, expenses, cashbook }

/// Status filter. Expenses use All · Not paid (= [due]) · Paid.
enum KhataFilter { all, overdue, due, paid }

/// Khata with tabs: totals, then Sales · Purchases · Expenses · Cashbook
/// for a month. The first three have a summary card, status filters and
/// rows; Cashbook is [CashbookView].
class KhataPage extends StatefulWidget {
  const KhataPage({super.key});

  @override
  State<KhataPage> createState() => _KhataPageState();
}

/// One row on a tab, whatever book it comes from.
class _Row {
  final String title;
  final String line;
  final String amount;
  final String status;
  final Color statusColor;
  final KhataFilter kind;
  final VoidCallback? onTap;

  const _Row({
    required this.title,
    required this.line,
    required this.amount,
    required this.status,
    required this.statusColor,
    required this.kind,
    this.onTap,
  });
}

class _KhataPageState extends State<KhataPage> {
  static const Color green = Color(0xFF1F6B45);
  static const Color red = Color(0xFFB5473A);
  static const Color orange = Color(0xFFB87512);
  static const Color ink = Color(0xFF1D2420);
  static const Color muted = Color(0xFF5D6A61);
  static const Color line = Color(0xFFE5EAE6);

  final sales = SalesService.instance;
  final tappers = TapperService.instance;
  final purchases = PurchaseService.instance;

  KhataTab tab = KhataTab.sales;
  KhataFilter filter = KhataFilter.all;
  late DateTime month; // first day of the shown month

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    month = DateTime(now.year, now.month);
  }

  bool _inMonth(DateTime d) => d.year == month.year && d.month == month.month;

  bool get _isThisMonth {
    final now = DateTime.now();
    return month.year == now.year && month.month == now.month;
  }

  /// On the Cashbook tab, the month the cashbook starts is the earliest.
  bool get _atCashbookStart {
    if (tab != KhataTab.cashbook) return false;
    final first = CashbookService.instance.firstMonth(DateTime.now());
    return !month.isAfter(first);
  }

  void _shiftMonth(int by) => setState(() {
    month = DateTime(month.year, month.month + by);
    filter = KhataFilter.all;
  });

  String get _monthName => const [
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
  ][month.month - 1];

  Future<void> _push(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  Future<void> _recordSale() async {
    final sale = await showRecordSaleSheet(context);
    if (!mounted) return;
    setState(() {
      if (sale != null) {
        final now = DateTime.now();
        month = DateTime(now.year, now.month);
        filter = KhataFilter.all;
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

  // ---------------------------------------------------------------------------
  // Data per tab

  List<Sale> get _monthSales =>
      sales.sales.where((s) => _inMonth(s.date)).toList();

  /// Money paid to tappers this month: wages, advances and bonuses.
  List<(TapperEntry, Tapper)> get _monthTapperPay =>
      tappers.allPayments().where((x) => _inMonth(x.$1.date)).toList();

  /// Farm expenses this month: fertiliser, acid, tools…
  List<Expense> get _monthOther =>
      ExpenseService.instance.expenses.where((e) => _inMonth(e.date)).toList();

  Future<void> _addExpense() async {
    final e = await showAddExpenseSheet(context);
    if (!mounted) return;
    setState(() {
      if (e != null) {
        final now = DateTime.now();
        month = DateTime(now.year, now.month);
        filter = KhataFilter.all;
      }
    });
    if (e != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${e.name} saved · ${formatRupees(e.amount)}')),
      );
    }
  }

  /// Express fares I paid, on trips delivered this month.
  List<TransportTrip> get _monthTransport => TransportService
      .instance
      .transportExpenses
      .where((t) => _inMonth(t.deliveredAt!))
      .toList();

  KhataFilter _saleKind(Sale s, DateTime now) => s.isPaid
      ? KhataFilter.paid
      : s.isOverdue(now)
      ? KhataFilter.overdue
      : KhataFilter.due;

  List<_Row> _salesRows() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // By sale number, newest first.
    final list = _monthSales
      ..sort((a, b) => b.saleNumber.compareTo(a.saleNumber));
    return [
      for (final s in list)
        () {
          final kind = _saleKind(s, now);
          final dueDay = DateTime(
            s.dueDate.year,
            s.dueDate.month,
            s.dueDate.day,
          );
          return _Row(
            title: s.saleNumber,
            line: formatShortDate(s.date),
            amount: formatRupees(s.net),
            status: switch (kind) {
              KhataFilter.paid => 'Paid',
              KhataFilter.overdue => 'Overdue',
              _ =>
                dueDay == today
                    ? 'Due today'
                    : 'Due ${formatShortDate(s.dueDate)}',
            },
            statusColor: switch (kind) {
              KhataFilter.paid => green,
              KhataFilter.overdue => red,
              _ => orange,
            },
            kind: kind,
            onTap: () => _push(SaleSlipPage(saleId: s.id)),
          );
        }(),
    ];
  }

  List<Purchase> get _monthPurchases =>
      purchases.purchases.where((p) => _inMonth(p.date)).toList();

  List<_Row> _purchaseRows() {
    final now = DateTime.now();
    // By purchase number, newest first.
    final list = _monthPurchases
      ..sort((a, b) => b.purchaseNumber.compareTo(a.purchaseNumber));
    return [
      for (final p in list)
        () {
          final kind = p.isPaid
              ? KhataFilter.paid
              : p.isOverdue(now)
              ? KhataFilter.overdue
              : KhataFilter.due;
          return _Row(
            title: p.purchaseNumber,
            line: formatShortDate(p.date),
            amount: formatRupees(p.amount),
            status: switch (kind) {
              KhataFilter.paid => 'Paid',
              KhataFilter.overdue => 'You owe · late',
              _ => 'You owe · ${formatShortDate(p.dueDate)}',
            },
            statusColor: switch (kind) {
              KhataFilter.paid => green,
              KhataFilter.overdue => red,
              _ => orange,
            },
            kind: kind,
            onTap: () => _push(PurchaseSlipPage(purchaseId: p.id)),
          );
        }(),
    ];
  }

  Future<void> _addPurchase() async {
    final p = await showAddPurchaseSheet(context);
    if (!mounted) return;
    setState(() {
      if (p != null) {
        final now = DateTime.now();
        month = DateTime(now.year, now.month);
        filter = KhataFilter.all;
      }
    });
    if (p != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${p.purchaseNumber} saved · ${formatRupees(p.amount)}'
            '${p.lotNumber == null ? '' : ' · ${p.lotNumber} added to My Stock'}',
          ),
        ),
      );
    }
  }

  List<_Row> _expenseRows() => [
    for (final (e, t) in _monthTapperPay)
      _Row(
        title: tappers.regNoOf(t),
        line: formatShortDate(e.date),
        amount: formatRupees(e.amount),
        status: '',
        statusColor: green,
        kind: KhataFilter.paid,
        onTap: () => _push(const MyTappersPage()),
      ),
    for (final e in _monthOther)
      _Row(
        title: e.name,
        line: formatShortDate(e.date),
        amount: formatRupees(e.amount),
        status: '',
        statusColor: green,
        kind: KhataFilter.paid,
      ),
    for (final t in _monthTransport)
      _Row(
        title: t.tripNumber,
        line: formatShortDate(t.bookedAt),
        amount: formatRupees(t.fare),
        status: '',
        statusColor: green,
        kind: KhataFilter.paid,
        onTap: () => _push(ExpressTripPage(tripId: t.id)),
      ),
  ];

  // ---------------------------------------------------------------------------
  // Layout

  @override
  Widget build(BuildContext context) {
    final monthSales = _monthSales;
    final now = DateTime.now();
    final sNet = monthSales.fold<double>(0, (t, s) => t + s.net);
    final sDue = monthSales.fold<double>(0, (t, s) => t + s.due);
    final sLate = monthSales.any((s) => s.isOverdue(now));
    final sKg = monthSales.fold<double>(0, (t, s) => t + s.kg);
    final tapperPay = _monthTapperPay;
    final other = _monthOther;
    final transport = _monthTransport;
    final eAmt =
        tapperPay.fold<double>(0, (t, x) => t + x.$1.amount) +
        other.fold<double>(0, (t, x) => t + x.amount) +
        transport.fold<double>(0, (t, x) => t + x.fare);
    final monthPurchases = _monthPurchases;
    final pAmt = monthPurchases.fold<double>(0, (t, p) => t + p.amount);
    final pOwed = monthPurchases.fold<double>(0, (t, p) => t + p.owed);
    final pKg = monthPurchases.fold<double>(0, (t, p) => t + p.kg);
    final pLate = monthPurchases.any((p) => p.isOverdue(now));

    final rows = switch (tab) {
      KhataTab.sales => _salesRows(),
      KhataTab.purchases => _purchaseRows(),
      KhataTab.expenses => _expenseRows(),
      KhataTab.cashbook => const <_Row>[],
    };
    final shown = rows
        .where((r) => filter == KhataFilter.all || r.kind == filter)
        .toList();

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('Khata'),
        backgroundColor: SheetStyle.background,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: OutlinedButton.icon(
              onPressed: () => showKhataReportSheet(context, month),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: const Text('PDF'),
              style: OutlinedButton.styleFrom(
                foregroundColor: green,
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFCFE0D5), width: 1.5),
                shape: const StadiumBorder(),
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: switch (tab) {
        KhataTab.sales => _fab('Record sale', _recordSale),
        KhataTab.purchases => _fab('Add purchase', _addPurchase),
        KhataTab.expenses => _fab('Add expense', _addExpense),
        KhataTab.cashbook => null,
      },
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          Row(
            children: [
              Expanded(child: _total("You'll get", sales.totalDue, green)),
              const SizedBox(width: 10),
              Expanded(child: _total("You'll give", purchases.totalOwed, red)),
            ],
          ),
          const SizedBox(height: 14),
          _tabBar(),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: _atCashbookStart ? null : () => _shiftMonth(-1),
                icon: Icon(
                  Icons.chevron_left,
                  color: _atCashbookStart ? const Color(0xFFC9D3CC) : green,
                ),
              ),
              Expanded(
                child: Text(
                  '$_monthName ${month.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: _isThisMonth ? null : () => _shiftMonth(1),
                icon: Icon(
                  Icons.chevron_right,
                  color: _isThisMonth ? const Color(0xFFC9D3CC) : green,
                ),
              ),
            ],
          ),
          ...switch (tab) {
            KhataTab.sales => [
              _summary('Sales in $_monthName', formatRupees(sNet), ink, [
                ('Sold', formatKg(sKg), ink),
                ('Received', formatRupees(sNet - sDue), green),
                (
                  'Still due',
                  sDue > 0.5 ? formatRupees(sDue) : 'Nil',
                  sDue < 0.5
                      ? green
                      : sLate
                      ? red
                      : orange,
                ),
              ]),
              const SizedBox(height: 12),
              _filters(rows, const [
                KhataFilter.all,
                KhataFilter.overdue,
                KhataFilter.due,
                KhataFilter.paid,
              ]),
              const SizedBox(height: 10),
              _rows(
                shown,
                rows.isEmpty
                    ? 'No sales in $_monthName.\nListing sales come in when you tap Mark as sold in My Listings.'
                    : 'No sales match this filter.',
              ),
            ],
            KhataTab.purchases => [
              _summary('Purchases in $_monthName', formatRupees(pAmt), ink, [
                ('Bought', formatKg(pKg), ink),
                ('Paid', formatRupees(pAmt - pOwed), green),
                (
                  'You owe',
                  pOwed > 0.5 ? formatRupees(pOwed) : 'Nil',
                  pOwed < 0.5
                      ? green
                      : pLate
                      ? red
                      : orange,
                ),
              ]),
              const SizedBox(height: 12),
              _filters(rows, const [
                KhataFilter.all,
                KhataFilter.overdue,
                KhataFilter.due,
                KhataFilter.paid,
              ]),
              const SizedBox(height: 10),
              _rows(
                shown,
                rows.isEmpty
                    ? 'No purchases in $_monthName.\nTap Add purchase when you buy from another grower or dealer.'
                    : 'No purchases match this filter.',
              ),
            ],
            KhataTab.expenses => [
              // Total, then the three kinds of expense under it.
              _summary('Spent in $_monthName', formatRupees(eAmt), ink, [
                (
                  'Tappers',
                  formatRupees(
                    tapperPay.fold<double>(0, (t, x) => t + x.$1.amount),
                  ),
                  ink,
                ),
                (
                  'Farm',
                  formatRupees(other.fold<double>(0, (t, x) => t + x.amount)),
                  ink,
                ),
                (
                  'Transport',
                  formatRupees(transport.fold<double>(0, (t, x) => t + x.fare)),
                  ink,
                ),
              ]),
              const SizedBox(height: 12),
              _rows(
                shown,
                'Nothing spent in $_monthName yet.\nTap Add expense, or pay a tapper from My Tappers.',
              ),
            ],
            KhataTab.cashbook => [
              CashbookView(month: month, onChanged: () => setState(() {})),
            ],
          },
        ],
      ),
    );
  }

  Widget _fab(String label, VoidCallback onTap) =>
      FloatingActionButton.extended(
        onPressed: onTap,
        backgroundColor: green,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.add),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      );

  Widget _total(String label, double amount, Color color) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, color: muted)),
        const SizedBox(height: 4),
        Text(
          formatRupees(amount),
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    ),
  );

  Widget _tabBar() {
    Color colorOf(KhataTab t) => switch (t) {
      KhataTab.sales => green,
      // Purchases and Expenses share the orange: both are money going out.
      KhataTab.purchases || KhataTab.expenses => orange,
      KhataTab.cashbook => green,
    };
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFE1E8E3),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final t in KhataTab.values)
            Expanded(
              child: Semantics(
                selected: tab == t,
                button: true,
                child: Material(
                  color: tab == t ? Colors.white : Colors.transparent,
                  elevation: tab == t ? 1 : 0,
                  borderRadius: BorderRadius.circular(11),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(11),
                    onTap: () => setState(() {
                      tab = t;
                      filter = KhataFilter.all;
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          switch (t) {
                            KhataTab.sales => RupeeArrowIcon(
                              moneyIn: true,
                              color: tab == t ? colorOf(t) : muted,
                              size: 20,
                            ),
                            KhataTab.purchases => RupeeArrowIcon(
                              moneyIn: false,
                              color: tab == t ? colorOf(t) : muted,
                              size: 20,
                            ),
                            KhataTab.expenses => Icon(
                              Icons.account_balance_wallet_outlined,
                              size: 20,
                              color: tab == t ? colorOf(t) : muted,
                            ),
                            KhataTab.cashbook => Icon(
                              Icons.menu_book_outlined,
                              size: 20,
                              color: tab == t ? colorOf(t) : muted,
                            ),
                          },
                          const SizedBox(height: 3),
                          Text(
                            switch (t) {
                              KhataTab.sales => 'Sales',
                              KhataTab.purchases => 'Purchases',
                              KhataTab.expenses => 'Expenses',
                              KhataTab.cashbook => 'Cashbook',
                            },
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: tab == t
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: tab == t ? colorOf(t) : muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _summary(
    String label,
    String big,
    Color bigColor,
    List<(String, String, Color)> figs,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: muted)),
          const SizedBox(height: 2),
          Text(
            big,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: bigColor,
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: Color(0xFFF0F3F1)),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final f in figs)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.$1,
                        style: const TextStyle(fontSize: 12, color: muted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        f.$2,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: f.$3,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _filters(List<_Row> rows, List<KhataFilter> options) {
    String label(KhataFilter f) => switch (f) {
      KhataFilter.all => 'All',
      KhataFilter.overdue => 'Overdue',
      KhataFilter.due => tab == KhataTab.expenses ? 'Not paid' : 'Due',
      KhataFilter.paid => 'Paid',
    };
    Color color(KhataFilter f) => switch (f) {
      KhataFilter.all => ink,
      KhataFilter.overdue => red,
      KhataFilter.due => tab == KhataTab.expenses ? red : orange,
      KhataFilter.paid => green,
    };
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFE7EDE8),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final f in options)
            Expanded(
              child: Semantics(
                selected: filter == f,
                button: true,
                child: Material(
                  color: filter == f ? Colors.white : Colors.transparent,
                  elevation: filter == f ? 1 : 0,
                  borderRadius: BorderRadius.circular(11),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(11),
                    onTap: () => setState(() => filter = f),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Column(
                        children: [
                          Text(
                            label(f),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: filter == f
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: color(f),
                            ),
                          ),
                          Text(
                            '${f == KhataFilter.all ? rows.length : rows.where((r) => r.kind == f).length}',
                            style: TextStyle(fontSize: 11, color: color(f)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _rows(List<_Row> shown, String emptyText) {
    if (shown.isEmpty) return _note(emptyText);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: line),
      ),
      child: Column(
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: Color(0xFFF0F3F1)),
            InkWell(
              onTap: shown[i].onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            shown[i].title,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            shown[i].line,
                            style: const TextStyle(fontSize: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          shown[i].amount,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (shown[i].status.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            shown[i].status,
                            style: TextStyle(
                              fontSize: 12,
                              color: shown[i].statusColor,
                            ),
                          ),
                        ],
                      ],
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

  Widget _note(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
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
}
