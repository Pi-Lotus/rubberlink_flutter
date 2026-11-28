/// Sample market rates per product type (₹/kg). Real rates will come from the
/// Rubber Board later; the Refresh/connection isn't built yet.
class MarketRates {
  MarketRates._();

  static const markets = ['Agartala', 'Kottayam', 'Kochi'];

  static const publishedOn = '02 Nov 2026';

  static const Map<String, Map<String, double>> _rates = {
    'Agartala': {'RSS 4': 288, 'RSS 5': 286, 'ISNR 20': 280},
    'Kottayam': {'RSS 4': 300, 'RSS 5': 294, 'ISNR 20': 280},
    'Kochi': {'RSS 4': 300, 'RSS 5': 294},
  };

  /// Sample rates from the day before, for the daily ▲▼ change.
  static const Map<String, Map<String, double>> _previous = {
    'Agartala': {'RSS 4': 286, 'RSS 5': 287, 'ISNR 20': 280},
    'Kottayam': {'RSS 4': 298, 'RSS 5': 294, 'ISNR 20': 281},
    'Kochi': {'RSS 4': 300, 'RSS 5': 292},
  };

  /// The market the grower last picked; shared by Sell and Post Listing.
  static String selected = markets.first;

  static Map<String, double> ratesFor(String market) => _rates[market] ?? {};

  /// Change since the previous day (₹/kg), or null if not known.
  static double? changeFor(String productType, [String? market]) {
    final m = market ?? selected;
    final now = _rates[m]?[productType];
    final before = _previous[m]?[productType];
    if (now == null || before == null) return null;
    return now - before;
  }

  static double? rateFor(String productType, [String? market]) =>
      ratesFor(market ?? selected)[productType];

  /// "Market ₹288 · +₹2", "= market", or a note when there's no rate.
  static String compare(String productType, double? price) {
    final rate = rateFor(productType);
    if (rate == null) return 'No market rate for this product type';
    final base = 'Market ₹${rate.round()}';
    if (price == null || price <= 0) return base;
    final diff = (price - rate).round();
    if (diff == 0) return '$base · = market';
    return diff > 0 ? '$base · +₹$diff' : '$base · −₹${diff.abs()}';
  }
}
