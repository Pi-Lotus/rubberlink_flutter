import '../core/storage/codecs.dart';
import '../models/sale.dart';
import '../models/sell_listing.dart';
import 'grower_inventory_service.dart';

/// Sales book. Saved on the device by AppStorage.
class SalesService {
  SalesService._();

  static final SalesService instance = SalesService._();

  static const paymentMethods = ['Cash', 'UPI', 'Bank transfer'];

  /// Reasons offered for each kind of deduction.
  static const kgCutReasons = [
    'Moisture',
    'Bag / tare',
    'Quality',
    'Dust / dirt',
    'Other',
  ];
  static const moneyCutReasons = [
    'Commission',
    'Quality',
    'Transport',
    'Loading',
    'Other',
  ];

  final List<Sale> _sales = [];
  final List<String> _buyers = [];
  int _lastNumber = 0;

  // Saving on the device.
  Json exportState() => {
    'sales': [for (final s in _sales) saleToJson(s)],
    'buyers': _buyers.toList(),
    'last': _lastNumber,
  };

  void importState(Json j) {
    clearAll();
    _sales.addAll(readList(j['sales']).map(saleFromJson));
    _buyers.addAll(readStrings(j['buyers']));
    _lastNumber = readInt(j['last']);
  }

  void clearAll() {
    _sales.clear();
    _buyers.clear();
    _lastNumber = 0;
  }

  /// Oldest first.
  List<Sale> get sales => List.unmodifiable(_sales);

  /// Buyers you've sold to, in the order first used.
  List<String> get buyers => List.unmodifiable(_buyers);

  Sale? saleById(String id) {
    for (final s in _sales) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Everything buyers still owe you.
  double get totalDue => _sales.fold<double>(0, (t, s) => t + s.due);

  /// What this buyer still owes you.
  double dueFrom(String buyer) => _sales
      .where((s) => s.buyer.toLowerCase() == buyer.toLowerCase())
      .fold<double>(0, (t, s) => t + s.due);

  /// Date of the latest sale to this buyer, or null.
  DateTime? lastSaleTo(String buyer) {
    DateTime? last;
    for (final s in _sales) {
      if (s.buyer.toLowerCase() != buyer.toLowerCase()) continue;
      if (last == null || s.date.isAfter(last)) last = s.date;
    }
    return last;
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// The chosen day at the current time of day; now when no day is given.
  static DateTime _at(DateTime? day) {
    final now = DateTime.now();
    if (day == null) return now;
    return DateTime(day.year, day.month, day.day, now.hour, now.minute);
  }

  String _nextNumber() => 'S-${(++_lastNumber).toString().padLeft(4, '0')}';

  String _cleanBuyer(String buyer) {
    final clean = buyer.trim();
    if (clean.isEmpty) throw StateError('Pick or type the buyer.');
    final known = _buyers.where((b) => b.toLowerCase() == clean.toLowerCase());
    if (known.isNotEmpty) return known.first;
    _buyers.add(clean);
    return clean;
  }

  /// Checks the numbers and returns the net amount.
  double _check({
    required double kg,
    required double rate,
    required List<SaleDeduction> deductions,
    required double paidNow,
  }) {
    if (kg <= 0) throw StateError('Enter the weighed kg.');
    if (rate <= 0) throw StateError('Enter the price per kg.');
    if (deductions.any((d) => d.amount <= 0)) {
      throw StateError('Each deduction needs an amount.');
    }
    final probe = Sale(
      id: '',
      saleNumber: '',
      date: DateTime.now(),
      buyer: '',
      productType: '',
      kg: kg,
      rate: rate,
      deductions: deductions,
      dueDate: DateTime.now(),
    );
    if (probe.kgCut >= kg) {
      throw StateError('Weight deductions must be less than the weighed kg.');
    }
    if (probe.net <= 0) {
      throw StateError('Deductions must be less than the sale amount.');
    }
    if (paidNow < 0 || paidNow > probe.net + 0.5) {
      throw StateError('Money got now can’t be more than the sale amount.');
    }
    return probe.net;
  }

  /// Due day: [dueDate] when given, else [dueInDays] after the sale day.
  DateTime _dueDay(DateTime saleDay, int dueInDays, DateTime? dueDate) {
    final due = dueDate != null
        ? _day(dueDate)
        : _day(saleDay).add(Duration(days: dueInDays));
    if (due.isBefore(_day(saleDay))) {
      throw StateError('The due date can’t be before the sale date.');
    }
    return due;
  }

  /// Mark as sold: completes the listing and adds the sale. Kg less than
  /// listed goes back to available in its lots. My Stock goes down by the
  /// weighed kg; kg deductions only change what the buyer pays for.
  Sale recordListingSale({
    required String listingId,
    required String buyer,
    required double kg,
    required double rate,
    List<SaleDeduction> deductions = const [],
    double paidNow = 0,
    String method = 'Cash',
    DateTime? date,
    int? dueInDays,
    DateTime? dueDate,
  }) {
    final inventory = GrowerInventoryService.instance;
    final listing = inventory.listingById(listingId);
    if (listing == null) throw StateError('Listing not found.');
    if (listing.status != ListingStatus.active) {
      throw StateError('Only active listings can be marked as sold.');
    }
    if (kg > listing.listedQuantity + 0.0001) {
      throw StateError(
        'Weighed kg is more than the ${listing.listedQuantity.round()} kg listed.',
      );
    }
    _check(kg: kg, rate: rate, deductions: deductions, paidNow: paidNow);
    final now = _at(date);
    final days =
        dueInDays ??
        (listing.terms?.paymentTiming == PaymentTiming.within7Days ? 7 : 0);
    final due = _dueDay(now, days, dueDate);
    final name = _cleanBuyer(buyer);

    inventory.completeListing(listingId, soldKg: kg);

    return _add(
      Sale(
        id: 'sale${_lastNumber + 1}',
        saleNumber: _nextNumber(),
        date: now,
        buyer: name,
        listingId: listing.listingId,
        listingNumber: listing.displayId,
        productType: listing.productType,
        kg: kg,
        rate: rate,
        deductions: List.unmodifiable(deductions),
        dueDate: due,
        payments: paidNow > 0
            ? [SalePayment(date: now, amount: paidNow, method: method)]
            : const [],
      ),
    );
  }

  /// A sale made directly to a dealer, not through a listing.
  /// My Stock isn't changed.
  Sale recordOutsideSale({
    required String buyer,
    required String productType,
    required double kg,
    required double rate,
    List<SaleDeduction> deductions = const [],
    double paidNow = 0,
    String method = 'Cash',
    int dueInDays = 0,
    DateTime? dueDate,
    DateTime? date,
  }) {
    _check(kg: kg, rate: rate, deductions: deductions, paidNow: paidNow);
    final now = _at(date);
    final due = _dueDay(now, dueInDays, dueDate);
    final name = _cleanBuyer(buyer);
    return _add(
      Sale(
        id: 'sale${_lastNumber + 1}',
        saleNumber: _nextNumber(),
        date: now,
        buyer: name,
        productType: productType,
        kg: kg,
        rate: rate,
        deductions: List.unmodifiable(deductions),
        dueDate: due,
        payments: paidNow > 0
            ? [SalePayment(date: now, amount: paidNow, method: method)]
            : const [],
      ),
    );
  }

  Sale _add(Sale sale) {
    _sales.add(sale);
    return sale;
  }

  /// Money received later for a sale.
  Sale addPayment(
    String saleId, {
    required double amount,
    required String method,
    DateTime? date,
  }) {
    final index = _sales.indexWhere((s) => s.id == saleId);
    if (index == -1) throw StateError('Sale not found.');
    final sale = _sales[index];
    if (amount <= 0) throw StateError('Enter the amount.');
    if (amount > sale.due + 0.5) {
      throw StateError('That is more than the amount still due.');
    }
    final updated = sale.copyWith(
      payments: [
        ...sale.payments,
        SalePayment(
          date: date ?? DateTime.now(),
          amount: amount,
          method: method,
        ),
      ],
    );
    _sales[index] = updated;
    return updated;
  }
}
