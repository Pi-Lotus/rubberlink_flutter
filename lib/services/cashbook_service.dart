import '../core/storage/codecs.dart';
import 'expense_service.dart';
import 'purchase_service.dart';
import 'sales_service.dart';
import 'tapper_service.dart';
import 'transport_service.dart';

/// Where a cashbook line came from, so a tap can open it.
enum CashSource { sale, purchase, tapper, farm, transport }

/// One money movement: in (+) or out (−).
class CashEntry {
  final DateTime date;

  /// S-0001, P-0001, TAP-0001, the farm expense name, or TRP-0001.
  final String ref;

  /// "Got for sale", "Paid for purchase", "Wages", "Farm expense"…
  final String what;

  /// Cash or UPI, when known.
  final String? how;

  /// Positive for money in, negative for money out.
  final double amount;
  final CashSource source;

  /// The sale, purchase, tapper or trip id, when [source] has one.
  final String? id;

  const CashEntry({
    required this.date,
    required this.ref,
    required this.what,
    required this.amount,
    required this.source,
    this.how,
    this.id,
  });

  bool get isIn => amount > 0;
}

/// The cashbook: every rupee in and out, made from what the other books
/// already hold. Only the opening balance is typed in, and it is saved by
/// AppStorage.
class CashbookService {
  CashbookService._();

  static final CashbookService instance = CashbookService._();

  /// Money in hand when the cashbook starts (the first month's opening).
  double _startBalance = 0;

  double get startBalance => _startBalance;

  Json exportState() => {'start': _startBalance};

  void importState(Json j) {
    clearAll();
    final v = j['start'];
    if (v is num && v >= 0) _startBalance = v.toDouble();
  }

  void clearAll() => _startBalance = 0;

  void setStartBalance(double amount) {
    if (amount < 0) throw StateError('Enter the amount.');
    _startBalance = amount;
  }

  /// Every movement, oldest first.
  List<CashEntry> entries() {
    final list = <CashEntry>[
      for (final s in SalesService.instance.sales)
        for (final p in s.payments)
          CashEntry(
            date: p.date,
            ref: s.saleNumber,
            what: 'Got for sale',
            how: p.method,
            amount: p.amount,
            source: CashSource.sale,
            id: s.id,
          ),
      for (final pu in PurchaseService.instance.purchases)
        for (final p in pu.payments)
          CashEntry(
            date: p.date,
            ref: pu.purchaseNumber,
            what: 'Paid for purchase',
            how: p.method,
            amount: -p.amount,
            source: CashSource.purchase,
            id: pu.id,
          ),
      for (final (e, t) in TapperService.instance.allPayments())
        CashEntry(
          date: e.date,
          ref: TapperService.instance.regNoOf(t),
          what: e.name,
          how: e.method,
          amount: -e.amount,
          source: CashSource.tapper,
          id: t.id,
        ),
      for (final e in ExpenseService.instance.expenses)
        CashEntry(
          date: e.date,
          ref: e.name,
          what: 'Farm expense',
          how: e.method,
          amount: -e.amount,
          source: CashSource.farm,
        ),
      for (final t in TransportService.instance.transportExpenses)
        CashEntry(
          date: t.deliveredAt ?? t.bookedAt,
          ref: t.tripNumber,
          what: 'Transport',
          amount: -t.fare,
          source: CashSource.transport,
          id: t.id,
        ),
    ];
    return list..sort((a, b) => a.date.compareTo(b.date));
  }

  /// The month the cashbook starts: the month of the oldest movement, or
  /// [now]'s month when there is none yet.
  DateTime firstMonth(DateTime now) {
    final all = entries();
    final d = all.isEmpty ? now : all.first.date;
    return DateTime(d.year, d.month);
  }

  static bool _inMonth(DateTime d, DateTime month) =>
      d.year == month.year && d.month == month.month;

  /// Movements in [month], oldest first.
  List<CashEntry> entriesIn(DateTime month) =>
      entries().where((e) => _inMonth(e.date, month)).toList();

  /// Money in hand at the start of [month]: the start balance plus
  /// everything before that month.
  double openingFor(DateTime month) =>
      balanceBefore(DateTime(month.year, month.month));

  /// Money in hand just before [moment]: the start balance plus every
  /// movement before it.
  double balanceBefore(DateTime moment) =>
      _startBalance +
      entries()
          .where((e) => e.date.isBefore(moment))
          .fold<double>(0, (t, e) => t + e.amount);

  /// Money in hand at the end of [month].
  double closingFor(DateTime month) =>
      openingFor(month) +
      entriesIn(month).fold<double>(0, (t, e) => t + e.amount);
}
