import '../core/storage/codecs.dart';
import '../models/market.dart';
import 'grower_inventory_service.dart';
import 'market_rates.dart';

/// What the market keeps on this phone: the dealer's buying / selling
/// switch, and which online deals are already in this phone's books. The
/// deals themselves live online (see OnlineDeals).
class MarketService {
  MarketService._();

  static final MarketService instance = MarketService._();

  /// The grades traded in the market.
  static const grades = ['RSS 4', 'RSS 5', 'ISNR 20'];

  static const weighReasons = ['Moisture', 'Dirt', 'Scale', 'Other'];
  static const cancelReasons = [
    'Truck problem',
    'Price changed',
    'Found elsewhere',
    'Other',
  ];
  static const payMethods = ['Cash', 'UPI'];

  /// Tags a seller gives a buyer, and a buyer gives a seller.
  static const buyerTags = ['Paid on time', 'Fair weighing', 'Came on time'];
  static const growerTags = ['Weight as said', 'Dry', 'Ready on time'];

  /// Today's market rate for a grade.
  static double rateOf(String productType) =>
      MarketRates.rateFor(productType) ?? 280;

  /// The dealer Market's switch: buying (the default) or selling.
  MarketSide side = MarketSide.buying;

  /// Online deals already in this phone's books: deal id → sale or
  /// purchase id. Paid: payments already recorded. Relisted: a listing
  /// sold in part → the listing for what's left.
  final Map<String, String> onlineBooked = {};
  final Set<String> onlinePaid = {};
  final Map<String, String> onlineRelisted = {};

  /// Kg of [productType] I can still sell from My Stock.
  double availableKg(String productType) {
    final inv = GrowerInventoryService.instance;
    return inv.stockEntries
        .where((s) => s.productType == productType)
        .fold<double>(
          0,
          (t, s) => t + inv.availableQuantityForStock(s.stockId),
        );
  }

  // ---------------------------------------------------------------------------
  // Saving (the old on-phone demo's deals and posts are left behind)

  Json exportState() => {
    'side': side.name,
    'onlineBooked': Map<String, String>.of(onlineBooked),
    'onlinePaid': onlinePaid.toList(),
    'onlineRelisted': Map<String, String>.of(onlineRelisted),
  };

  void importState(Json j) {
    clearAll();
    side = readEnum(MarketSide.values, j['side'], MarketSide.buying);
    for (final (key, into) in [
      ('onlineBooked', onlineBooked),
      ('onlineRelisted', onlineRelisted),
    ]) {
      final m = j[key];
      if (m is Map) {
        for (final e in m.entries) {
          if (e.key is String && e.value is String) {
            into[e.key as String] = e.value as String;
          }
        }
      }
    }
    onlinePaid.addAll(readStrings(j['onlinePaid']));
  }

  void clearAll() {
    side = MarketSide.buying;
    onlineBooked.clear();
    onlinePaid.clear();
    onlineRelisted.clear();
  }
}
