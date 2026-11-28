enum StockSource { ownPlantation, purchased }

extension StockSourceLabel on StockSource {
  String get label {
    switch (this) {
      case StockSource.ownPlantation:
        return 'Own plantation';
      case StockSource.purchased:
        return 'Purchased';
    }
  }
}

/// A change to a lot's weight after it was recorded, such as loss while
/// drying or a damaged portion. Negative amounts reduce the lot.
class StockAdjustment {
  final double amount;
  final String reason;
  final DateTime date;

  const StockAdjustment({
    required this.amount,
    required this.reason,
    required this.date,
  });
}

class StockEntry {
  /// Internal unique ID.
  final String stockId;

  /// Short, human-readable ID shown to growers and buyers, e.g. LOT-0012.
  final String lotNumber;

  final String productType;

  /// Weight when the lot was first recorded.
  final double quantity;

  final double soldQuantity;

  /// When the rubber was produced (or bought). Used for oldest-first selling.
  final DateTime productionDate;

  /// When the entry was created in the app.
  final DateTime dateRecorded;

  final StockSource source;

  final String? remarks;
  final List<StockAdjustment> adjustments;

  const StockEntry({
    required this.stockId,
    required this.lotNumber,
    required this.productType,
    required this.quantity,
    this.soldQuantity = 0,
    required this.productionDate,
    required this.dateRecorded,
    this.source = StockSource.ownPlantation,
    this.remarks,
    this.adjustments = const [],
  });

  double get adjustedTotal =>
      adjustments.fold<double>(0, (sum, item) => sum + item.amount);

  /// Weight after adjustments.
  double get currentQuantity => quantity + adjustedTotal;

  double get remainingQuantity => currentQuantity - soldQuantity;

  StockEntry copyWith({
    String? productType,
    double? quantity,
    double? soldQuantity,
    DateTime? productionDate,
    StockSource? source,
    String? Function()? remarks,
    List<StockAdjustment>? adjustments,
  }) {
    return StockEntry(
      stockId: stockId,
      lotNumber: lotNumber,
      productType: productType ?? this.productType,
      quantity: quantity ?? this.quantity,
      soldQuantity: soldQuantity ?? this.soldQuantity,
      productionDate: productionDate ?? this.productionDate,
      dateRecorded: dateRecorded,
      source: source ?? this.source,
      remarks: remarks != null ? remarks() : this.remarks,
      adjustments: adjustments ?? this.adjustments,
    );
  }
}

/// Product types a grower can record.
class StockProducts {
  static const List<String> all = [
    'RSS 3',
    'RSS 4',
    'RSS 5',
    'Non-graded Sheet',
    'Field Scrap',
  ];
}
