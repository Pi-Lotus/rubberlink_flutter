import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/models/sell_listing.dart';
import 'package:rubberlink_flutter/models/stock_entry.dart';
import 'package:rubberlink_flutter/services/grower_inventory_service.dart';
import 'package:rubberlink_flutter/widgets/stock_widgets.dart';

void main() {
  final inventory = GrowerInventoryService.instance;

  StockEntry addLot(String product, double kg, DateTime produced) {
    final stock = StockEntry(
      stockId: inventory.generateStockId(),
      lotNumber: inventory.generateLotNumber(),
      productType: product,
      quantity: kg,
      productionDate: produced,
      dateRecorded: DateTime.now(),
    );
    inventory.addStockEntry(stock);
    return stock;
  }

  test('stock lots: numbering, listing, adjust, edit and delete rules', () {
    final older = addLot('RSS 4', 300, DateTime(2026, 1, 1));
    final newer = addLot('RSS 4', 200, DateTime(2026, 2, 1));

    expect(older.lotNumber, 'LOT-0001');
    expect(newer.lotNumber, 'LOT-0002');

    // Selling "this lot" draws from the newer lot first, even though
    // oldest-first would pick the older one.
    inventory.addListing(
      SellListing(
        listingId: inventory.generateListingId(),
        stockId: newer.stockId,
        productType: 'RSS 4',
        listedQuantity: 150,
        askingPrice: 180,
        listedAt: DateTime.now(),
      ),
    );
    expect(inventory.listedQuantityForStock(newer.stockId), 150);
    expect(inventory.listedQuantityForStock(older.stockId), 0);
    expect(inventory.listingsForStock(newer.stockId), hasLength(1));

    // Listed lot can't be deleted, have its product type changed, or shrunk below 150 kg.
    expect(() => inventory.deleteStockEntry(newer.stockId), throwsStateError);
    expect(
      () => inventory.updateStockEntry(newer.copyWith(productType: 'RSS 3')),
      throwsStateError,
    );
    expect(
      () => inventory.updateStockEntry(newer.copyWith(quantity: 100)),
      throwsStateError,
    );
    expect(
      () => inventory.adjustStock(newer.stockId, -60, 'Damaged'),
      throwsStateError,
    );

    // Drying loss within the free 50 kg is fine.
    inventory.adjustStock(newer.stockId, -12, 'Drying loss');
    expect(inventory.stockById(newer.stockId)!.currentQuantity, 188);
    expect(inventory.availableQuantityForStock(newer.stockId), 38);

    // Untouched lot can be edited and deleted.
    inventory.updateStockEntry(
      older.copyWith(productType: 'RSS 3', remarks: () => 'Smoke house'),
    );
    expect(inventory.stockById(older.stockId)!.remarks, 'Smoke house');
    inventory.deleteStockEntry(older.stockId);
    expect(inventory.stockById(older.stockId), isNull);

    // Lot numbers are not reused after a delete.
    expect(
      addLot('Field Scrap', 50, DateTime(2026, 3, 1)).lotNumber,
      'LOT-0003',
    );
  });

  test('lot status: partly listed, fully listed, sold out', () {
    final lot = addLot('Non-graded Sheet', 100, DateTime(2026, 4, 1));
    StockStatus status() => StockStatus.of(
      inventory.stockById(lot.stockId)!,
      inventory.listedQuantityForStock(lot.stockId),
    );

    expect(status(), StockStatus.inStock);

    String list(double kg) {
      final id = inventory.generateListingId();
      inventory.addListing(
        SellListing(
          listingId: id,
          stockId: lot.stockId,
          productType: 'Non-graded Sheet',
          listedQuantity: kg,
          askingPrice: 150,
          listedAt: DateTime.now(),
        ),
      );
      return id;
    }

    final first = list(40);
    expect(status(), StockStatus.partlyListed);

    final second = list(60);
    expect(status(), StockStatus.fullyListed);

    // Selling one listing still leaves the rest fully listed.
    inventory.completeListing(first);
    expect(status(), StockStatus.fullyListed);

    inventory.completeListing(second);
    expect(status(), StockStatus.soldOut);
  });
}
