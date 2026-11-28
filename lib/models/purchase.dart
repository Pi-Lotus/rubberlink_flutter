import 'sale.dart';

/// Rubber bought from another grower or dealer.
class Purchase {
  final String id;

  /// Short number shown to people, e.g. P-0001.
  final String purchaseNumber;
  final DateTime date;
  final String seller;
  final String productType;

  /// Weight on the scale, before any kg deduction.
  final double kg;
  final double rate;

  /// What you took off when buying, in kg or rupees (same shape as a
  /// sale's deductions).
  final List<SaleDeduction> deductions;

  /// When the rest of the money should be paid.
  final DateTime dueDate;

  /// Money paid to the seller (same shape as money got for a sale).
  final List<SalePayment> payments;

  /// The lot this purchase became in My Stock, if added.
  final String? stockId;
  final String? lotNumber;

  const Purchase({
    required this.id,
    required this.purchaseNumber,
    required this.date,
    required this.seller,
    required this.productType,
    required this.kg,
    required this.rate,
    this.deductions = const [],
    required this.dueDate,
    this.payments = const [],
    this.stockId,
    this.lotNumber,
  });

  /// Kg taken off the weight.
  double get kgCut =>
      deductions.where((d) => d.isKg).fold<double>(0, (t, d) => t + d.amount);

  /// Weight you pay for; this is what goes into My Stock.
  double get paidKg => kg - kgCut;

  /// Rupees taken off the amount.
  double get cut =>
      deductions.where((d) => !d.isKg).fold<double>(0, (t, d) => t + d.amount);

  double get gross => paidKg * rate;

  /// What you pay the seller in all.
  double get amount => gross - cut;
  double get paid => payments.fold<double>(0, (t, p) => t + p.amount);

  /// Still to pay; never below zero.
  double get owed {
    final left = amount - paid;
    return left > 0.005 ? left : 0;
  }

  bool get isPaid => owed < 0.5;

  /// Past its due date (by whole days) and not fully paid.
  bool isOverdue(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return !isPaid && dueDay.isBefore(today);
  }

  Purchase copyWith({List<SalePayment>? payments}) => Purchase(
    id: id,
    purchaseNumber: purchaseNumber,
    date: date,
    seller: seller,
    productType: productType,
    kg: kg,
    rate: rate,
    deductions: deductions,
    dueDate: dueDate,
    payments: payments ?? this.payments,
    stockId: stockId,
    lotNumber: lotNumber,
  );
}
