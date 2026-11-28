import '../core/storage/codecs.dart';
import '../models/sell_listing.dart';
import '../models/stock_entry.dart';

/// One listing that drew rubber from a particular lot.
class StockListingUse {
  final SellListing listing;
  final double quantity;

  const StockListingUse({required this.listing, required this.quantity});
}

class GrowerInventoryService {
  GrowerInventoryService._();

  static final GrowerInventoryService instance = GrowerInventoryService._();

  static const double outsideStockLimit = 100.0;

  /// Adjustment reasons that can only reduce a lot.
  static const lossOnlyReasons = {'Drying loss', 'Damaged'};

  static const double _epsilon = 0.000001;

  final List<StockEntry> _stockEntries = [];
  final List<SellListing> _listings = [];

  int _lastLotNumber = 0;
  int _lastListingNumber = 0;

  // ---------------------------------------------------------------------------
  // Saving on the device

  Json exportState() => {
    'stock': [for (final s in _stockEntries) stockToJson(s)],
    'listings': [for (final l in _listings) listingToJson(l)],
    'lastLot': _lastLotNumber,
    'lastListing': _lastListingNumber,
  };

  void importState(Json j) {
    clearAll();
    _stockEntries.addAll(readList(j['stock']).map(stockFromJson));
    _listings.addAll(readList(j['listings']).map(listingFromJson));
    _lastLotNumber = readInt(j['lastLot']);
    _lastListingNumber = readInt(j['lastListing']);
  }

  void clearAll() {
    _stockEntries.clear();
    _listings.clear();
    _lastLotNumber = 0;
    _lastListingNumber = 0;
  }

  List<StockEntry> get stockEntries => List.unmodifiable(_stockEntries);

  List<SellListing> get listings => List.unmodifiable(_listings);

  /// Current weight of all lots, after adjustments.
  double get totalStock {
    return _stockEntries.fold<double>(
      0,
      (total, stock) => total + stock.currentQuantity,
    );
  }

  // Active My Stock listings only.
  double get listedStock {
    return _listings
        .where(
          (listing) =>
              listing.source == ListingSource.myStock &&
              listing.status == ListingStatus.active,
        )
        .fold<double>(0, (total, listing) => total + listing.listedQuantity);
  }

  double get soldStock {
    return _stockEntries.fold<double>(
      0,
      (total, stock) => total + stock.soldQuantity,
    );
  }

  /// Rubber on hand that is not sold and not in an active listing.
  double get availableStock => totalStock - listedStock - soldStock;

  // Combined available quantity for a product type.
  double availableQuantityForProduct(String productType) {
    return _stockEntries
        .where((stock) => stock.productType == productType)
        .fold<double>(
          0,
          (total, stock) => total + availableQuantityForStock(stock.stockId),
        );
  }

  // Active Outside Stock quantity.
  double get outsideStockListedQuantity {
    return _listings
        .where(
          (listing) =>
              listing.source == ListingSource.outsideStock &&
              listing.status == ListingStatus.active,
        )
        .fold<double>(0, (total, listing) => total + listing.listedQuantity);
  }

  double get remainingOutsideStockCapacity {
    return outsideStockLimit - outsideStockListedQuantity;
  }

  StockEntry? stockById(String stockId) {
    for (final stock in _stockEntries) {
      if (stock.stockId == stockId) return stock;
    }
    return null;
  }

  /// Quantity of a lot held in active listings.
  double listedQuantityForStock(String stockId) {
    return _listings
        .where(
          (listing) =>
              listing.source == ListingSource.myStock &&
              listing.status == ListingStatus.active,
        )
        .fold<double>(0, (total, listing) {
          final allocated = listing.allocations
              .where((allocation) => allocation.stockId == stockId)
              .fold<double>(0, (sum, allocation) => sum + allocation.quantity);

          return total + allocated;
        });
  }

  // Available quantity for an individual stock entry.
  double availableQuantityForStock(String stockId) {
    final stock = _stockEntries.firstWhere((stock) => stock.stockId == stockId);

    return stock.currentQuantity -
        stock.soldQuantity -
        listedQuantityForStock(stockId);
  }

  /// Every listing (any status) that used this lot, newest first.
  List<StockListingUse> listingsForStock(String stockId) {
    final uses = <StockListingUse>[];

    for (final listing in _listings) {
      final quantity = listing.allocations
          .where((allocation) => allocation.stockId == stockId)
          .fold<double>(0, (sum, allocation) => sum + allocation.quantity);

      if (quantity > 0) {
        uses.add(StockListingUse(listing: listing, quantity: quantity));
      }
    }

    uses.sort((a, b) => b.listing.listedAt.compareTo(a.listing.listedAt));
    return uses;
  }

  /// True once any of the lot is sold or in an active listing.
  bool isStockCommitted(String stockId) {
    final stock = stockById(stockId);
    if (stock == null) return false;
    return stock.soldQuantity > 0 || listedQuantityForStock(stockId) > 0;
  }

  String generateStockId() {
    var stockId = 'RL-STK-${DateTime.now().microsecondsSinceEpoch}';

    while (_stockEntries.any((stock) => stock.stockId == stockId)) {
      stockId = 'RL-STK-${DateTime.now().microsecondsSinceEpoch}';
    }

    return stockId;
  }

  /// Next short lot number, e.g. LOT-0001. Numbers are never reused,
  /// even after a lot is deleted.
  String generateLotNumber() {
    _lastLotNumber++;
    return 'LOT-${_lastLotNumber.toString().padLeft(4, '0')}';
  }

  /// The number the next new lot will get, without using it up.
  String peekNextLotNumber() =>
      'LOT-${(_lastLotNumber + 1).toString().padLeft(4, '0')}';

  void addStockEntry(StockEntry stock) {
    final alreadyExists = _stockEntries.any(
      (entry) => entry.stockId == stock.stockId,
    );

    if (alreadyExists) {
      throw StateError('Stock ID already exists.');
    }

    if (stock.quantity <= 0) {
      throw StateError('Stock quantity must be greater than zero.');
    }

    _stockEntries.add(stock);
  }

  /// Replaces a lot's details. Sold or listed rubber limits what can change.
  void updateStockEntry(StockEntry updated) {
    final index = _indexOfStock(updated.stockId);
    final existing = _stockEntries[index];

    if (updated.quantity <= 0) {
      throw StateError('Stock quantity must be greater than zero.');
    }

    final committed = isStockCommitted(existing.stockId);

    if (committed && updated.productType != existing.productType) {
      throw StateError(
        'Product type can\'t change once part of this lot is '
        'listed or sold.',
      );
    }

    final used =
        existing.soldQuantity + listedQuantityForStock(existing.stockId);

    if (updated.currentQuantity + _epsilon < used) {
      throw StateError(
        'Quantity can\'t be less than the ${used.toStringAsFixed(1)} kg '
        'already listed or sold.',
      );
    }

    // Keep sold quantity and adjustments managed by the service.
    _stockEntries[index] = updated.copyWith(
      soldQuantity: existing.soldQuantity,
      adjustments: existing.adjustments,
    );
  }

  /// Deletes a lot. Only allowed while none of it is listed or sold.
  void deleteStockEntry(String stockId) {
    final index = _indexOfStock(stockId);

    if (isStockCommitted(stockId)) {
      throw StateError(
        'This lot can\'t be deleted because part of it is listed or sold.',
      );
    }

    _stockEntries.removeAt(index);
  }

  /// Records a weight change, e.g. -12 kg for drying loss.
  void adjustStock(String stockId, double amount, String reason) {
    final index = _indexOfStock(stockId);
    final stock = _stockEntries[index];

    if (amount.abs() < _epsilon) {
      throw StateError('Enter an amount other than zero.');
    }

    if (reason.trim().isEmpty) {
      throw StateError('Enter a reason for the adjustment.');
    }

    // Drying and damage only ever make a lot lighter.
    if (amount > 0 && lossOnlyReasons.contains(reason.trim())) {
      throw StateError('${reason.trim()} can only reduce a lot.');
    }

    final newCurrent = stock.currentQuantity + amount;
    final used = stock.soldQuantity + listedQuantityForStock(stockId);

    if (newCurrent + _epsilon < used) {
      throw StateError(
        'This lot can go down by at most '
        '${(stock.currentQuantity - used).toStringAsFixed(1)} kg.',
      );
    }

    _stockEntries[index] = stock.copyWith(
      adjustments: [
        ...stock.adjustments,
        StockAdjustment(
          amount: amount,
          reason: reason.trim(),
          date: DateTime.now(),
        ),
      ],
    );
  }

  int _indexOfStock(String stockId) {
    final index = _stockEntries.indexWhere((stock) => stock.stockId == stockId);

    if (index == -1) {
      throw StateError('Stock entry not found.');
    }

    return index;
  }

  String generateListingId() {
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    var listingId = 'RL-LST-$timestamp';

    while (_listings.any((listing) => listing.listingId == listingId)) {
      listingId = 'RL-LST-${DateTime.now().microsecondsSinceEpoch}';
    }

    return listingId;
  }

  // Allocate My Stock oldest-first. A preferred lot, if given, is used first.
  List<StockAllocation> _allocateStockFIFO(
    String productType,
    double quantity, {
    String? preferredStockId,
  }) {
    final matchingStocks =
        _stockEntries
            .where((stock) => stock.productType == productType)
            .toList()
          ..sort((a, b) {
            if (a.stockId == preferredStockId) return -1;
            if (b.stockId == preferredStockId) return 1;
            return a.productionDate.compareTo(b.productionDate);
          });

    var remaining = quantity;
    final allocations = <StockAllocation>[];

    for (final stock in matchingStocks) {
      if (remaining <= 0) break;

      final available = availableQuantityForStock(stock.stockId);

      if (available <= 0) continue;

      final allocated = available < remaining ? available : remaining;

      allocations.add(
        StockAllocation(stockId: stock.stockId, quantity: allocated),
      );

      remaining -= allocated;
    }

    if (remaining > _epsilon) {
      throw StateError('Insufficient available stock.');
    }

    return allocations;
  }

  // Add a listing.
  void addListing(SellListing listing) {
    final duplicateId = _listings.any(
      (item) => item.listingId == listing.listingId,
    );

    if (duplicateId) {
      throw StateError('Listing ID already exists.');
    }

    if (listing.listedQuantity <= 0) {
      throw StateError('Listing quantity must be greater than zero.');
    }

    List<StockAllocation> allocations = [];

    if (listing.source == ListingSource.myStock) {
      if (listing.productType.trim().isEmpty) {
        throw StateError('Please select a product type.');
      }

      allocations = _allocateStockFIFO(
        listing.productType,
        listing.listedQuantity,
        preferredStockId: listing.stockId,
      );
    } else {
      if (listing.productType.trim().isEmpty) {
        throw StateError('Please select a product type.');
      }

      if (listing.listedQuantity > remainingOutsideStockCapacity) {
        throw StateError(
          'Only ${remainingOutsideStockCapacity.toStringAsFixed(1)} kg '
          'of Outside Stock capacity remains.',
        );
      }
    }

    final savedListing = listing.copyWith(
      listingNumber: generateListingNumber(),
      stockId: allocations.isNotEmpty ? allocations.first.stockId : null,
      allocations: allocations,
    );

    _listings.add(savedListing);
  }

  // Cancel an active listing.
  void cancelListing(String listingId) {
    final index = _listings.indexWhere(
      (listing) => listing.listingId == listingId,
    );

    if (index == -1) {
      throw StateError('Listing not found.');
    }

    final listing = _listings[index];

    if (listing.status != ListingStatus.active) {
      throw StateError('Only active listings can be cancelled.');
    }

    _listings[index] = listing.copyWith(
      status: ListingStatus.cancelled,
      cancelledAt: DateTime.now(),
    );
  }

  /// Completes a listing. [soldKg] (weighed at sale) may be less than listed;
  /// the shortfall is taken off the last lots and goes back to available.
  void completeListing(String listingId, {double? soldKg}) {
    final listingIndex = _listings.indexWhere(
      (listing) => listing.listingId == listingId,
    );

    if (listingIndex == -1) {
      throw StateError('Listing not found.');
    }

    final listing = _listings[listingIndex];

    if (listing.status != ListingStatus.active) {
      throw StateError('Only active listings can be completed.');
    }

    if (soldKg != null &&
        (soldKg <= 0 || soldKg > listing.listedQuantity + _epsilon)) {
      throw StateError('Sold kg must be more than 0 and not above listed.');
    }

    // What each lot actually gave: trim the shortfall from the last lots.
    var shortfall = soldKg == null ? 0.0 : listing.listedQuantity - soldKg;
    final sold = <StockAllocation>[];
    for (final a in listing.allocations.reversed) {
      final cut = shortfall > a.quantity ? a.quantity : shortfall;
      shortfall -= cut;
      if (a.quantity - cut > _epsilon) {
        sold.insert(
          0,
          StockAllocation(stockId: a.stockId, quantity: a.quantity - cut),
        );
      }
    }

    if (listing.source == ListingSource.myStock) {
      // Validate every allocation before changing any stock.
      for (final allocation in sold) {
        final stockIndex = _stockEntries.indexWhere(
          (stock) => stock.stockId == allocation.stockId,
        );

        if (stockIndex == -1) {
          throw StateError('Associated stock entry not found.');
        }

        if (allocation.quantity >
            _stockEntries[stockIndex].remainingQuantity + _epsilon) {
          throw StateError('Insufficient remaining stock.');
        }
      }

      // Deduct sold quantity from each allocated stock entry.
      for (final allocation in sold) {
        final stockIndex = _stockEntries.indexWhere(
          (stock) => stock.stockId == allocation.stockId,
        );

        final stock = _stockEntries[stockIndex];

        _stockEntries[stockIndex] = stock.copyWith(
          soldQuantity: stock.soldQuantity + allocation.quantity,
        );
      }
    }

    // Outside Stock does not change My Stock.
    _listings[listingIndex] = listing.copyWith(
      status: ListingStatus.completed,
      completedAt: DateTime.now(),
      allocations: soldKg == null ? null : sold,
    );
  }

  /// Next short listing number, e.g. LST-0001. Never reused.
  String generateListingNumber() {
    _lastListingNumber++;
    return 'LST-${_lastListingNumber.toString().padLeft(4, '0')}';
  }

  /// Posts one listing made of kg taken from the chosen lots of [productType].
  /// [quantities] maps stockId to kg; lots with 0 kg are left out.
  SellListing addLotListing({
    required String productType,
    required Map<String, double> quantities,
    required double price,
    required ListingTerms terms,
  }) {
    final allocations = <StockAllocation>[];

    for (final entry in quantities.entries) {
      if (entry.value.abs() < _epsilon) continue;
      if (entry.value < 0) {
        throw StateError('Quantities can\'t be negative.');
      }

      final stock = stockById(entry.key);
      if (stock == null) throw StateError('Stock entry not found.');
      if (stock.productType != productType) {
        throw StateError('${stock.lotNumber} is not $productType.');
      }

      final available = availableQuantityForStock(stock.stockId);
      if (entry.value > available + _epsilon) {
        throw StateError(
          '${stock.lotNumber} has only ${available.toStringAsFixed(1)} kg.',
        );
      }

      allocations.add(
        StockAllocation(stockId: stock.stockId, quantity: entry.value),
      );
    }

    final total = allocations.fold<double>(0, (t, a) => t + a.quantity);
    if (total <= 0) throw StateError('Enter how many kg to list.');
    if (price <= 0) throw StateError('Enter a price per kg.');
    if (!terms.availableUntil.isAfter(terms.availableFrom)) {
      throw StateError('Available until must be after available from.');
    }

    final listing = SellListing(
      listingId: generateListingId(),
      listingNumber: generateListingNumber(),
      source: ListingSource.myStock,
      stockId: allocations.first.stockId,
      productType: productType,
      allocations: allocations,
      listedQuantity: total,
      askingPrice: price,
      listedAt: DateTime.now(),
      terms: terms,
    );

    _listings.add(listing);
    return listing;
  }

  SellListing? listingById(String listingId) {
    for (final listing in _listings) {
      if (listing.listingId == listingId) return listing;
    }
    return null;
  }

  /// Marks active listings whose "available until" has passed as expired.
  /// Their kg goes back to available in the lots. Returns how many expired.
  int expireOverdue([DateTime? now]) {
    final time = now ?? DateTime.now();
    var count = 0;
    for (var i = 0; i < _listings.length; i++) {
      final listing = _listings[i];
      final until = listing.terms?.availableUntil;
      if (listing.status == ListingStatus.active &&
          until != null &&
          until.isBefore(time)) {
        _listings[i] = listing.copyWith(status: ListingStatus.expired);
        count++;
      }
    }
    return count;
  }

  /// Completed sales that took rubber from this lot.
  List<SellListing> salesForStock(String stockId) {
    return listingsForStock(stockId)
        .map((use) => use.listing)
        .where((listing) => listing.status == ListingStatus.completed)
        .toList();
  }

  /// Date of the lot's most recent completed sale, if any.
  DateTime? lastSaleDate(String stockId) {
    DateTime? latest;
    for (final sale in salesForStock(stockId)) {
      final date = sale.completedAt ?? sale.listedAt;
      if (latest == null || date.isAfter(latest)) latest = date;
    }
    return latest;
  }
}
