/// One farm expense: what it was for, how much, how it was paid and when.
/// Separate from tapper wages, which live in the wages book.
class Expense {
  final String id;

  /// What it was for, e.g. "Fertiliser".
  final String name;
  final double amount;

  /// Cash, UPI or Bank transfer, when known. The form doesn't ask.
  final String? method;
  final DateTime date;

  const Expense({
    required this.id,
    required this.name,
    required this.amount,
    this.method,
    required this.date,
  });
}
