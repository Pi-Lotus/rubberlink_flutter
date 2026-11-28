/// Money received for a sale.
class SalePayment {
  final DateTime date;
  final double amount;

  /// Cash, UPI or Bank transfer.
  final String method;

  const SalePayment({
    required this.date,
    required this.amount,
    required this.method,
  });
}

/// What a buyer took off: weight before pricing, or money after.
enum DeductionKind { kg, money }

/// One deduction on a sale, e.g. "Moisture −3 kg" or "Commission −₹150".
class SaleDeduction {
  final DeductionKind kind;
  final String reason;

  /// Kg for [DeductionKind.kg], rupees for [DeductionKind.money].
  final double amount;

  const SaleDeduction({
    required this.kind,
    required this.reason,
    required this.amount,
  });

  bool get isKg => kind == DeductionKind.kg;
}

/// One sale to a buyer: from a listing (Mark as sold) or made outside the app.
class Sale {
  final String id;

  /// Short number shown to people, e.g. S-0001.
  final String saleNumber;
  final DateTime date;
  final String buyer;

  /// Set when the sale came from a listing.
  final String? listingId;
  final String? listingNumber;

  final String productType;

  /// Weight on the scale, before any kg deduction. My Stock goes down by
  /// this much.
  final double kg;
  final double rate;

  /// What the buyer took off, in kg or rupees.
  final List<SaleDeduction> deductions;

  /// When the rest of the money should arrive.
  final DateTime dueDate;
  final List<SalePayment> payments;

  const Sale({
    required this.id,
    required this.saleNumber,
    required this.date,
    required this.buyer,
    this.listingId,
    this.listingNumber,
    required this.productType,
    required this.kg,
    required this.rate,
    this.deductions = const [],
    required this.dueDate,
    this.payments = const [],
  });

  bool get fromListing => listingId != null;

  /// Kg taken off the weight.
  double get kgCut =>
      deductions.where((d) => d.isKg).fold<double>(0, (t, d) => t + d.amount);

  /// Weight the buyer pays for.
  double get paidKg => kg - kgCut;

  /// Rupees taken off the amount.
  double get cut =>
      deductions.where((d) => !d.isKg).fold<double>(0, (t, d) => t + d.amount);

  double get gross => paidKg * rate;
  double get net => gross - cut;
  double get received => payments.fold<double>(0, (t, p) => t + p.amount);

  /// Still to come; never below zero.
  double get due {
    final left = net - received;
    return left > 0.005 ? left : 0;
  }

  bool get isPaid => due < 0.5;

  /// Past its due date (by whole days) and not fully paid.
  bool isOverdue(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return !isPaid && dueDay.isBefore(today);
  }

  Sale copyWith({List<SalePayment>? payments}) => Sale(
    id: id,
    saleNumber: saleNumber,
    date: date,
    buyer: buyer,
    listingId: listingId,
    listingNumber: listingNumber,
    productType: productType,
    kg: kg,
    rate: rate,
    deductions: deductions,
    dueDate: dueDate,
    payments: payments ?? this.payments,
  );
}
