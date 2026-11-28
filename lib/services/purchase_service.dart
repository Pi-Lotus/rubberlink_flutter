import '../core/storage/codecs.dart';
import '../models/purchase.dart';
import '../models/sale.dart';
import '../models/stock_entry.dart';
import 'grower_inventory_service.dart';

/// Purchases book. Saved on the device by AppStorage.
class PurchaseService {
  PurchaseService._();

  static final PurchaseService instance = PurchaseService._();

  static const paymentMethods = ['Cash', 'UPI', 'Bank transfer'];

  final List<Purchase> _purchases = [];
  final List<String> _sellers = [];
  int _lastNumber = 0;

  // Saving on the device.
  Json exportState() => {
    'purchases': [for (final p in _purchases) purchaseToJson(p)],
    'sellers': _sellers.toList(),
    'last': _lastNumber,
  };

  void importState(Json j) {
    clearAll();
    _purchases.addAll(readList(j['purchases']).map(purchaseFromJson));
    _sellers.addAll(readStrings(j['sellers']));
    _lastNumber = readInt(j['last']);
  }

  void clearAll() {
    _purchases.clear();
    _sellers.clear();
    _lastNumber = 0;
  }

  /// Oldest first.
  List<Purchase> get purchases => List.unmodifiable(_purchases);

  /// People you've bought from, in the order first used.
  List<String> get sellers => List.unmodifiable(_sellers);

  Purchase? purchaseById(String id) {
    for (final p in _purchases) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Everything you still owe sellers.
  double get totalOwed => _purchases.fold<double>(0, (t, p) => t + p.owed);

  /// What this seller is still owed.
  double owedTo(String seller) => _purchases
      .where((p) => p.seller.toLowerCase() == seller.toLowerCase())
      .fold<double>(0, (t, p) => t + p.owed);

  /// Date of the latest purchase from this seller, or null.
  DateTime? lastPurchaseFrom(String seller) {
    DateTime? last;
    for (final p in _purchases) {
      if (p.seller.toLowerCase() != seller.toLowerCase()) continue;
      if (last == null || p.date.isAfter(last)) last = p.date;
    }
    return last;
  }

  /// Records a purchase. With [addToStock] it also becomes a new lot in
  /// My Stock (source: Purchased) holding the paid weight: the weighed kg
  /// less any kg deductions. Money is worked out on that paid weight, less
  /// any rupee deductions. The rest is due on [dueDate], or [dueInDays]
  /// after the purchase day.
  Purchase recordPurchase({
    required String seller,
    required String productType,
    required double kg,
    required double rate,
    List<SaleDeduction> deductions = const [],
    double paidNow = 0,
    String method = 'Cash',
    int dueInDays = 0,
    DateTime? dueDate,
    bool addToStock = true,
    DateTime? date,
  }) {
    final name = seller.trim();
    if (name.isEmpty) throw StateError('Pick or type who you bought from.');
    if (kg <= 0) throw StateError('Enter the weight bought.');
    if (rate <= 0) throw StateError('Enter the price per kg.');
    if (deductions.any((d) => d.amount <= 0)) {
      throw StateError('Each deduction needs an amount.');
    }

    // The chosen day, at the current time of day.
    final clock = DateTime.now();
    final now = date == null
        ? clock
        : DateTime(date.year, date.month, date.day, clock.hour, clock.minute);
    final day = DateTime(now.year, now.month, now.day);
    final due = dueDate != null
        ? DateTime(dueDate.year, dueDate.month, dueDate.day)
        : DateTime(now.year, now.month, now.day + dueInDays);
    if (due.isBefore(day)) {
      throw StateError('The due date can’t be before the purchase date.');
    }

    final probe = Purchase(
      id: '',
      purchaseNumber: '',
      date: now,
      seller: name,
      productType: productType,
      kg: kg,
      rate: rate,
      deductions: deductions,
      dueDate: due,
    );
    if (probe.kgCut >= kg) {
      throw StateError('Weight deductions must be less than the weighed kg.');
    }
    if (probe.amount <= 0) {
      throw StateError('Deductions must be less than the amount.');
    }
    if (paidNow < 0 || paidNow > probe.amount + 0.5) {
      throw StateError('Money paid now can’t be more than the amount.');
    }

    final known = _sellers.where((s) => s.toLowerCase() == name.toLowerCase());
    final cleanName = known.isNotEmpty ? known.first : name;
    if (known.isEmpty) _sellers.add(cleanName);

    String? stockId;
    String? lotNumber;
    if (addToStock) {
      final inventory = GrowerInventoryService.instance;
      final lot = StockEntry(
        stockId: inventory.generateStockId(),
        lotNumber: inventory.generateLotNumber(),
        productType: productType,
        quantity: probe.paidKg,
        productionDate: now,
        dateRecorded: clock,
        source: StockSource.purchased,
        remarks: 'Bought from $cleanName',
      );
      inventory.addStockEntry(lot);
      stockId = lot.stockId;
      lotNumber = lot.lotNumber;
    }

    final purchase = Purchase(
      id: 'pur${_lastNumber + 1}',
      purchaseNumber: 'P-${(++_lastNumber).toString().padLeft(4, '0')}',
      date: now,
      seller: cleanName,
      productType: productType,
      kg: kg,
      rate: rate,
      deductions: List.unmodifiable(deductions),
      dueDate: due,
      payments: paidNow > 0
          ? [SalePayment(date: now, amount: paidNow, method: method)]
          : const [],
      stockId: stockId,
      lotNumber: lotNumber,
    );
    _purchases.add(purchase);
    return purchase;
  }

  /// Money paid to the seller later.
  Purchase pay(
    String purchaseId, {
    required double amount,
    required String method,
    DateTime? date,
  }) {
    final index = _purchases.indexWhere((p) => p.id == purchaseId);
    if (index == -1) throw StateError('Purchase not found.');
    final p = _purchases[index];
    if (amount <= 0) throw StateError('Enter the amount paid.');
    if (amount > p.owed + 0.5) {
      throw StateError('That is more than the ${p.owed.round()} you owe.');
    }
    final updated = p.copyWith(
      payments: [
        ...p.payments,
        SalePayment(
          date: date ?? DateTime.now(),
          amount: amount,
          method: method,
        ),
      ],
    );
    _purchases[index] = updated;
    return updated;
  }

  /// Deletes a purchase and its lot. Refused if any of the lot is listed or sold.
  void deletePurchase(String purchaseId) {
    final index = _purchases.indexWhere((p) => p.id == purchaseId);
    if (index == -1) throw StateError('Purchase not found.');
    final stockId = _purchases[index].stockId;
    if (stockId != null) {
      final inventory = GrowerInventoryService.instance;
      if (inventory.isStockCommitted(stockId)) {
        throw StateError(
          'Part of ${_purchases[index].lotNumber} is listed or sold, so this purchase can’t be deleted.',
        );
      }
      if (inventory.stockById(stockId) != null) {
        inventory.deleteStockEntry(stockId);
      }
    }
    _purchases.removeAt(index);
  }
}
