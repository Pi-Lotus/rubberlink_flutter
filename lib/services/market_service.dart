import '../core/formatters.dart';
import '../core/storage/codecs.dart';
import '../models/market.dart';
import '../models/sell_listing.dart';
import 'grower_inventory_service.dart';
import 'market_rates.dart';
import 'purchase_service.dart';
import 'sales_service.dart';

/// A buyer in the demo market.
class SampleBuyer {
  final String name;
  final String alias;
  final double km;
  final bool verified;
  final String trust;

  const SampleBuyer(this.name, this.alias, this.km, this.verified, this.trust);
}

/// The market, as an on-phone demo: sample buyers and growers answer at
/// once. Deals still land in the real books: a sale or purchase in Khata
/// at pickup, and the payment when it's confirmed.
///
/// Growers only sell: the grower app shows the selling side. The buying
/// side (offers on growers' listings, wanted posts) is kept for the dealer
/// app and isn't shown to growers.
///
/// Rules: the grower confirms last, buyers may take part of a listing, and
/// growers see a buyer's name only once the deal is made.
class MarketService {
  MarketService._();

  static final MarketService instance = MarketService._();

  static const buyers = [
    SampleBuyer('Ratan Traders', 'Buyer 1', 9, true, 'Paid 20 growers on time'),
    SampleBuyer(
      'Das Rubber Co.',
      'Buyer 2',
      20,
      false,
      'Paid 6 growers · 1 late',
    ),
    SampleBuyer(
      'Sarkar & Sons',
      'Buyer 3',
      11,
      true,
      'Paid 11 growers on time',
    ),
    SampleBuyer('Hill Latex Depot', 'Buyer 4', 31, false, 'New on RubberLink'),
  ];

  static const sampleListings = [
    SampleListing(
      id: 'SL1',
      growerName: 'Bimal Debbarma',
      place: 'Jirania',
      km: 6,
      productType: 'RSS 4',
      kg: 420,
      priceDelta: 2,
      daysLeft: 6,
      paymentTerms: 'On pickup',
      deals: 12,
    ),
    SampleListing(
      id: 'SL2',
      growerName: 'Mina Tripura',
      place: 'Dukli',
      km: 12,
      productType: 'RSS 5',
      kg: 180,
      priceDelta: 1,
      daysLeft: 5,
      paymentTerms: 'On pickup',
      deals: 4,
    ),
    SampleListing(
      id: 'SL3',
      growerName: 'Sujit Paul',
      place: 'Mohanpur',
      km: 14,
      productType: 'RSS 4',
      kg: 380,
      priceDelta: -2,
      daysLeft: 3,
      paymentTerms: 'Within 7 days',
      deals: 7,
    ),
    SampleListing(
      id: 'SL4',
      growerName: 'Sujit Paul',
      place: 'Mohanpur',
      km: 15,
      productType: 'RSS 5',
      kg: 250,
      priceDelta: -1,
      daysLeft: 1,
      paymentTerms: 'On pickup',
      deals: 7,
    ),
    SampleListing(
      id: 'SL5',
      growerName: 'Prodip Saha',
      place: 'Bishalgarh',
      km: 22,
      productType: 'ISNR 20',
      kg: 300,
      priceDelta: 0,
      daysLeft: 8,
      paymentTerms: 'On pickup',
      deals: 3,
    ),
    SampleListing(
      id: 'SL6',
      growerName: 'Anjali Reang',
      place: 'Khowai',
      km: 24,
      productType: 'RSS 4',
      kg: 600,
      priceDelta: 0,
      daysLeft: 9,
      paymentTerms: 'Advance + balance',
      deals: 20,
    ),
  ];

  static const sampleWanted = [
    SampleWanted(
      id: 'SW1',
      buyer: 0,
      productType: 'RSS 4',
      kg: 1000,
      maxDelta: 1,
      daysLeft: 7,
    ),
    SampleWanted(
      id: 'SW2',
      buyer: 3,
      productType: 'RSS 5',
      kg: 500,
      maxDelta: -1,
      daysLeft: 12,
    ),
  ];

  /// Who buys from dealers: factories and bigger traders.
  static const factories = [
    SampleBuyer(
      'Tripura Rubber Works',
      'Factory 1',
      48,
      true,
      'Pays in 3 days · verified factory',
    ),
    SampleBuyer(
      'Barak Traders',
      'Trader 1',
      35,
      true,
      'Paid 30 sellers on time',
    ),
    SampleBuyer(
      'North East Latex Ltd',
      'Factory 2',
      60,
      false,
      'Pays in 7 days',
    ),
  ];

  /// Factories' wanted posts, for a dealer selling.
  static const factoryWanted = [
    SampleWanted(
      id: 'FW1',
      buyer: 0,
      productType: 'RSS 4',
      kg: 5000,
      maxDelta: 3,
      daysLeft: 10,
    ),
    SampleWanted(
      id: 'FW2',
      buyer: 2,
      productType: 'RSS 5',
      kg: 2000,
      maxDelta: 1,
      daysLeft: 14,
    ),
  ];

  /// The wanted posts a seller sees: buyers' (grower) or factories'
  /// (dealer).
  static List<SampleWanted> wantedFor({required bool dealer}) =>
      dealer ? factoryWanted : sampleWanted;

  static SampleWanted? sampleWantedById(String id) {
    for (final w in [...sampleWanted, ...factoryWanted]) {
      if (w.id == id) return w;
    }
    return null;
  }

  /// Who posted [w]: a factory for FW posts, else a buyer.
  static SampleBuyer buyerOf(SampleWanted w) =>
      (factoryWanted.contains(w) ? factories : buyers)[w.buyer];

  /// Growers who answer my wanted posts: name, place, km.
  static const _responders = [
    ('Bimal Debbarma', 'Jirania', 6.0),
    ('Anjali Reang', 'Khowai', 24.0),
    ('Mina Tripura', 'Dukli', 12.0),
  ];

  static const weighReasons = ['Moisture', 'Dirt', 'Scale', 'Other'];
  static const cancelReasons = [
    'Truck problem',
    'Price changed',
    'Found elsewhere',
    'Other',
  ];
  static const payMethods = ['Cash', 'UPI'];
  static const buyerTags = ['Paid on time', 'Fair weighing', 'Came on time'];
  static const growerTags = ['Weight as said', 'Dry', 'Ready on time'];

  /// The dealer Market's switch: buying (the default) or selling.
  MarketSide side = MarketSide.buying;
  final List<MarketDeal> _deals = [];
  final List<WantedPost> _wanted = [];

  /// My listings that already got their sample offer.
  final Set<String> _offeredListings = {};

  /// Kg bought from each sample listing.
  final Map<String, double> _taken = {};
  int _lastDeal = 0;
  int _lastWanted = 0;
  int _nextBuyer = 0;

  /// Online deals already in this phone's books: deal id → sale or
  /// purchase id. Paid: payments already recorded. Relisted: a listing
  /// sold in part → the listing for what's left.
  final Map<String, String> onlineBooked = {};
  final Set<String> onlinePaid = {};
  final Map<String, String> onlineRelisted = {};

  // ---------------------------------------------------------------------------
  // Saving

  Json exportState() => {
    'side': side.name,
    'deals': [for (final d in _deals) _dealToJson(d)],
    'wanted': [for (final w in _wanted) _wantedToJson(w)],
    'offered': _offeredListings.toList(),
    'taken': Map<String, double>.of(_taken),
    'lastDeal': _lastDeal,
    'lastWanted': _lastWanted,
    'nextBuyer': _nextBuyer,
    'onlineBooked': Map<String, String>.of(onlineBooked),
    'onlinePaid': onlinePaid.toList(),
    'onlineRelisted': Map<String, String>.of(onlineRelisted),
  };

  void importState(Json j) {
    clearAll();
    side = readEnum(MarketSide.values, j['side'], MarketSide.buying);
    _deals.addAll(readList(j['deals']).map(_dealFromJson));
    _wanted.addAll(readList(j['wanted']).map(_wantedFromJson));
    _offeredListings.addAll(readStrings(j['offered']));
    final taken = j['taken'];
    if (taken is Map) {
      for (final e in taken.entries) {
        if (e.key is String && e.value is num) {
          _taken[e.key as String] = (e.value as num).toDouble();
        }
      }
    }
    _lastDeal = readInt(j['lastDeal']);
    _lastWanted = readInt(j['lastWanted']);
    _nextBuyer = readInt(j['nextBuyer']);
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
    _deals.clear();
    _wanted.clear();
    _offeredListings.clear();
    _taken.clear();
    _lastDeal = 0;
    _lastWanted = 0;
    _nextBuyer = 0;
    onlineBooked.clear();
    onlinePaid.clear();
    onlineRelisted.clear();
  }

  // ---------------------------------------------------------------------------
  // Reading

  static double rateOf(String productType) =>
      MarketRates.rateFor(productType) ?? 280;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Newest first.
  List<MarketDeal> get deals =>
      List.of(_deals)..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<MarketDeal> dealsFor(MarketSide s) =>
      deals.where((d) => d.mySide == s).toList();

  MarketDeal? dealById(String id) {
    for (final d in _deals) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// The open deal on one of my listings, if any.
  MarketDeal? openDealForListing(String listingId) {
    for (final d in _deals) {
      if (d.listingId == listingId && d.isOpen) return d;
    }
    return null;
  }

  List<WantedPost> get myWanted =>
      List.of(_wanted)..sort((a, b) => b.postedAt.compareTo(a.postedAt));

  WantedPost? wantedById(String id) {
    for (final w in _wanted) {
      if (w.id == id) return w;
    }
    return null;
  }

  double samplePrice(SampleListing l) => rateOf(l.productType) + l.priceDelta;

  double sampleKgLeft(SampleListing l) => l.kg - (_taken[l.id] ?? 0);

  SampleListing? sampleListingById(String id) {
    for (final l in sampleListings) {
      if (l.id == id) return l;
    }
    return null;
  }

  /// Sample listings still for sale, nearest first.
  List<SampleListing> availableListings({String? productType}) =>
      sampleListings
          .where((l) => sampleKgLeft(l) > 0.5)
          .where((l) => productType == null || l.productType == productType)
          .toList()
        ..sort((a, b) => a.km.compareTo(b.km));

  double wantedMaxPrice(SampleWanted w) => rateOf(w.productType) + w.maxDelta;

  /// My active Sell listings from My Stock.
  List<SellListing> get myListings => GrowerInventoryService.instance.listings
      .where(
        (l) =>
            l.status == ListingStatus.active &&
            l.source == ListingSource.myStock,
      )
      .toList();

  /// Where my listing's price sits among sample listings of the same grade:
  /// (place, out of how many), cheapest first.
  (int, int) rankOf(SellListing l) {
    final others = availableListings(productType: l.productType);
    final cheaper = others.where((o) => samplePrice(o) < l.askingPrice).length;
    return (cheaper + 1, others.length + 1);
  }

  /// Made-up but steady views for a listing: more each day it's live.
  int viewsOf(SellListing l) {
    final days = DateTime.now().difference(l.listedAt).inDays;
    return 6 + l.listingId.hashCode.abs() % 20 + days * 5;
  }

  int callsOf(SellListing l) => viewsOf(l) ~/ 8;

  /// Kg of [productType] I can still offer from My Stock.
  double availableKg(String productType) {
    final inv = GrowerInventoryService.instance;
    return inv.stockEntries
        .where((s) => s.productType == productType)
        .fold<double>(
          0,
          (t, s) => t + inv.availableQuantityForStock(s.stockId),
        );
  }

  /// What waits on me in a deal, or null when I'm waiting on the other side.
  /// Sample parties answer at once, so most waits are mine.
  String? myTurn(MarketDeal d) {
    final s = d.isSelling;
    return switch (d.status) {
      DealStatus.offered => s ? 'Answer the offer' : null,
      DealStatus.countered => s ? null : 'Answer the counter',
      DealStatus.agreed => s ? 'Confirm the deal' : null,
      DealStatus.confirmed => s ? null : 'Weigh at pickup',
      DealStatus.weighing => s ? 'Check the weight' : null,
      DealStatus.pickedUp => s ? null : 'Pay the grower',
      DealStatus.paidMarked => s ? 'Check the payment' : null,
      DealStatus.paid => d.myStars == null ? 'Rate the deal' : null,
      DealStatus.cancelled => null,
    };
  }

  /// One line on where a deal stands.
  String statusLine(MarketDeal d) {
    final s = d.isSelling;
    return switch (d.status) {
      DealStatus.offered =>
        s
            ? 'New offer · ${formatRupees(d.price)}/kg'
            : 'Waiting for the grower',
      DealStatus.countered =>
        s ? 'Waiting for the buyer' : 'Grower asks ${formatRupees(d.price)}/kg',
      DealStatus.agreed =>
        s ? 'Buyer agreed · confirm it' : 'Waiting for the grower to confirm',
      DealStatus.confirmed =>
        'Pickup ${formatShortDate(d.pickupDate)}'
            '${s && _day(DateTime.now()).isAfter(_day(d.pickupDate)) ? ' · buyer didn’t come' : ''}',
      DealStatus.weighing =>
        s
            ? 'Buyer weighed ${formatKg(d.weighedKg ?? 0)}'
            : 'Waiting for the grower',
      DealStatus.pickedUp =>
        s ? 'Picked up · waiting for payment' : 'Picked up · to pay',
      DealStatus.paidMarked => s ? 'Buyer says paid' : 'Waiting for the grower',
      DealStatus.paid => d.myStars == null ? 'Paid · rate the deal' : 'Done',
      DealStatus.cancelled => 'Cancelled',
    };
  }

  /// The buyer didn't come by the pickup day.
  bool isNoShow(MarketDeal d, [DateTime? now]) =>
      d.isSelling &&
      d.status == DealStatus.confirmed &&
      _day(now ?? DateTime.now()).isAfter(_day(d.pickupDate));

  // ---------------------------------------------------------------------------
  // Helpers

  MarketDeal _need(String id) {
    final d = dealById(id);
    if (d == null) throw StateError('Deal not found.');
    return d;
  }

  void _expect(MarketDeal d, DealStatus s) {
    if (d.status != s) throw StateError('This step is already done.');
  }

  void _say(
    MarketDeal d,
    bool fromMe,
    String text, {
    double? price,
    double? kg,
  }) => d.messages.add(
    DealMessage(
      fromMe: fromMe,
      text: text,
      at: DateTime.now(),
      price: price,
      kg: kg,
    ),
  );

  String _nextNumber() => 'MD-${(++_lastDeal).toString().padLeft(4, '0')}';

  static double _round(double v) => v.roundToDouble();

  static String _terms(SellListing l) =>
      l.terms?.paymentTiming.label ?? 'On pickup';

  // ---------------------------------------------------------------------------
  // Selling side (this phone is the grower)

  /// Each of my live listings gets one offer from a sample buyer (a
  /// factory or trader when [toDealer]), a little under my price. Every
  /// other one is a part order (half the kg). Returns how many new offers
  /// came.
  int receiveSampleOffers({bool toDealer = false}) {
    final from = toDealer ? factories : buyers;
    var count = 0;
    for (final l in myListings) {
      if (_offeredListings.contains(l.listingId)) continue;
      if (openDealForListing(l.listingId) != null) continue;
      _offeredListings.add(l.listingId);
      final b = from[_nextBuyer % from.length];
      final part = _nextBuyer.isOdd && l.listedQuantity >= 100;
      _nextBuyer++;
      final kg = part
          ? (l.listedQuantity / 2 / 10).roundToDouble() * 10
          : l.listedQuantity;
      final price = _round(l.askingPrice - 2);
      final pickup = _day(DateTime.now()).add(const Duration(days: 3));
      final d = MarketDeal(
        id: 'deal${_lastDeal + 1}',
        number: _nextNumber(),
        mySide: MarketSide.selling,
        productType: l.productType,
        listingId: l.listingId,
        otherName: b.name,
        otherAlias: b.alias,
        otherPlace: 'Agartala',
        otherKm: b.km,
        otherVerified: b.verified,
        otherTrust: b.trust,
        askPrice: l.askingPrice,
        price: price,
        kg: kg,
        pickupDate: pickup,
        status: DealStatus.offered,
        paymentTerms: _terms(l),
        createdAt: DateTime.now(),
      );
      _say(
        d,
        false,
        'Can you do ${formatRupees(price)}? I can pick up on '
        '${formatShortDate(pickup)}.',
        price: price,
        kg: kg,
      );
      _deals.add(d);
      count++;
    }
    return count;
  }

  /// I take the buyer's price. The grower confirms last, so this makes the
  /// deal.
  void acceptOffer(String id) {
    final d = _need(id);
    _expect(d, DealStatus.offered);
    _say(d, true, 'Accepted ${formatRupees(d.price)}/kg.');
    _confirm(d);
  }

  /// I ask for more. The sample buyer takes it when it's within ₹3 of
  /// their offer, else meets me halfway.
  void counter(String id, double price) {
    final d = _need(id);
    _expect(d, DealStatus.offered);
    if (price <= d.price) {
      throw StateError(
        'Ask for more than their ${formatRupees(d.price)}, or accept it.',
      );
    }
    final theirs = d.price;
    d.price = price;
    d.status = DealStatus.countered;
    _say(d, true, 'Can you do ${formatRupees(price)}?', price: price, kg: d.kg);
    if (price <= theirs + 3) {
      d.status = DealStatus.agreed;
      _say(d, false, 'OK, ${formatRupees(price)} done.');
    } else {
      final mid = _round((theirs + price) / 2);
      d.price = mid;
      d.status = DealStatus.offered;
      _say(
        d,
        false,
        'Too high for me. ${formatRupees(mid)}?',
        price: mid,
        kg: d.kg,
      );
    }
  }

  /// The buyer agreed to my price; I make the deal.
  void confirm(String id) {
    final d = _need(id);
    _expect(d, DealStatus.agreed);
    _confirm(d);
  }

  void _confirm(MarketDeal d) {
    d.status = DealStatus.confirmed;
    _say(
      d,
      d.isSelling,
      'Deal made: ${formatKg(d.kg)} at ${formatRupees(d.price)}/kg. '
      'Pickup ${formatShortDate(d.pickupDate)}.',
    );
  }

  /// Demo: the sample buyer comes, weighs, and finds a little less
  /// (moisture). I then agree or give my own weight.
  void buyerArrives(String id) {
    final d = _need(id);
    _expect(d, DealStatus.confirmed);
    final less = d.kg < 2
        ? 0.0
        : (d.kg * 0.02).roundToDouble().clamp(1.0, d.kg - 1.0);
    d.weighedKg = d.kg - less;
    d.weighReason = 'Moisture';
    d.weighedByMe = false;
    d.status = DealStatus.weighing;
    _say(
      d,
      false,
      'Weighed ${formatKg(d.weighedKg!)} (${formatKg(less)} less · moisture). '
      'New total ${formatRupees(d.weighedKg! * d.price)}.',
    );
  }

  /// I agree to the buyer's weight: the sale goes in Khata.
  void agreeWeight(String id) {
    final d = _need(id);
    _expect(d, DealStatus.weighing);
    _say(d, true, 'Agreed ${formatKg(d.weighedKg!)}.');
    _bookSale(d);
  }

  /// My own weight instead; the sample buyer agrees.
  void ownWeight(String id, double kg) {
    final d = _need(id);
    _expect(d, DealStatus.weighing);
    if (kg <= 0 || kg > d.kg + 0.001) {
      throw StateError('Enter up to the ${formatKg(d.kg)} agreed.');
    }
    d.weighedKg = kg;
    d.weighedByMe = true;
    _say(d, true, 'My scale says ${formatKg(kg)}.');
    _say(d, false, 'OK, ${formatKg(kg)}.');
    _bookSale(d);
  }

  void _bookSale(MarketDeal d) {
    final listing = GrowerInventoryService.instance.listingById(d.listingId!);
    if (listing == null || listing.status != ListingStatus.active) {
      throw StateError(
        'This listing was closed in My Listings, so it can’t be sold here.',
      );
    }
    final sale = SalesService.instance.recordListingSale(
      listingId: d.listingId!,
      buyer: d.otherName,
      kg: d.finalKg,
      rate: d.price,
      dueInDays: d.paymentTerms == PaymentTiming.within7Days.label ? 7 : 0,
    );
    d.saleId = sale.id;
    d.status = DealStatus.pickedUp;
    _say(d, true, '${sale.saleNumber} added to Khata.');
  }

  /// Demo: the sample buyer pays the full amount by UPI.
  void buyerPays(String id) {
    final d = _need(id);
    _expect(d, DealStatus.pickedUp);
    final sale = SalesService.instance.sales.firstWhere(
      (s) => s.id == d.saleId,
    );
    d.paidAmount = sale.due;
    d.paidMethod = 'UPI';
    d.paidRef = (4000 + d.id.hashCode.abs() % 6000).toString();
    d.status = DealStatus.paidMarked;
    _say(
      d,
      false,
      'Paid ${formatRupees(d.paidAmount!)} by UPI · ref ${d.paidRef}.',
    );
  }

  /// I got the money: it goes on the sale (and so in the cashbook).
  void gotPayment(String id) {
    final d = _need(id);
    _expect(d, DealStatus.paidMarked);
    SalesService.instance.addPayment(
      d.saleId!,
      amount: d.paidAmount!,
      method: d.paidMethod ?? 'UPI',
    );
    d.status = DealStatus.paid;
    _say(d, true, 'Got it, thank you.');
  }

  void notReceived(String id) {
    final d = _need(id);
    _expect(d, DealStatus.paidMarked);
    d.status = DealStatus.pickedUp;
    d.paidAmount = null;
    _say(d, true, 'The money hasn’t come yet. Please check.');
  }

  /// No-show: give the buyer one more day.
  void oneMoreDay(String id) {
    final d = _need(id);
    _expect(d, DealStatus.confirmed);
    d.pickupDate = _day(DateTime.now()).add(const Duration(days: 1));
    _say(d, true, 'Please pick up by ${formatShortDate(d.pickupDate)}.');
  }

  /// A sample buyer's wanted post: I offer from one lot. A listing is made
  /// for it (so the kg is held), and the buyer agrees at once when my price
  /// is within their limit.
  MarketDeal offerToWanted(
    String wantedId, {
    required String stockId,
    required double kg,
    required double price,
  }) {
    final w = sampleWantedById(wantedId);
    if (w == null) throw StateError('Post not found.');
    if (kg <= 0) throw StateError('Enter how much to offer.');
    if (kg > w.kg + 0.001) {
      throw StateError('They want only ${formatKg(w.kg)}.');
    }
    if (price <= 0) throw StateError('Enter your price.');
    final inv = GrowerInventoryService.instance;
    if (kg > inv.availableQuantityForStock(stockId) + 0.001) {
      throw StateError('That lot doesn’t have ${formatKg(kg)} free.');
    }
    final now = DateTime.now();
    final listingId = inv.generateListingId();
    inv.addListing(
      SellListing(
        listingId: listingId,
        stockId: stockId,
        productType: w.productType,
        listedQuantity: kg,
        askingPrice: price,
        listedAt: now,
        terms: ListingTerms.standard(now)
            .copyWith(visibility: ListingVisibility.chosenBuyers),
      ),
    );
    _offeredListings.add(listingId);
    final b = buyerOf(w);
    final max = wantedMaxPrice(w);
    final d = MarketDeal(
      id: 'deal${_lastDeal + 1}',
      number: _nextNumber(),
      mySide: MarketSide.selling,
      productType: w.productType,
      listingId: listingId,
      wantedId: w.id,
      otherName: b.name,
      otherAlias: b.alias,
      otherPlace: 'Agartala',
      otherKm: b.km,
      otherVerified: b.verified,
      otherTrust: b.trust,
      askPrice: price,
      price: price,
      kg: kg,
      pickupDate: _day(now).add(const Duration(days: 2)),
      status: DealStatus.countered,
      paymentTerms: 'On pickup',
      createdAt: now,
    );
    _say(
      d,
      true,
      'I can give ${formatKg(kg)} for your post.',
      price: price,
      kg: kg,
    );
    if (price <= max + 0.001) {
      d.status = DealStatus.agreed;
      _say(d, false, 'OK, ${formatRupees(price)} done.');
    } else {
      d.price = max;
      d.status = DealStatus.offered;
      _say(d, false, 'My limit is ${formatRupees(max)}.', price: max, kg: kg);
    }
    _deals.add(d);
    return d;
  }

  // ---------------------------------------------------------------------------
  // Buying side (this phone is the buyer)

  /// I offer on a sample listing. The grower confirms when I'm within ₹1 of
  /// their price, else counters halfway.
  MarketDeal makeOffer(
    String sampleId, {
    required double price,
    required double kg,
    required DateTime pickup,
  }) {
    final l = sampleListingById(sampleId);
    if (l == null) throw StateError('Listing not found.');
    final left = sampleKgLeft(l);
    if (price <= 0) throw StateError('Enter your price.');
    if (kg <= 0) throw StateError('Enter how much you want.');
    if (kg > left + 0.001) {
      throw StateError('Only ${formatKg(left)} is for sale.');
    }
    final today = _day(DateTime.now());
    if (_day(pickup).isBefore(today)) {
      throw StateError('Pick a pickup day from today on.');
    }
    final ask = samplePrice(l);
    final d = MarketDeal(
      id: 'deal${_lastDeal + 1}',
      number: _nextNumber(),
      mySide: MarketSide.buying,
      productType: l.productType,
      sampleListingId: l.id,
      otherName: l.growerName,
      otherAlias: 'Grower in ${l.place}',
      otherPlace: l.place,
      otherKm: l.km,
      otherVerified: true,
      otherTrust: '${l.deals} deals',
      askPrice: ask,
      price: price,
      kg: kg,
      pickupDate: _day(pickup),
      status: DealStatus.offered,
      paymentTerms: l.paymentTerms,
      createdAt: DateTime.now(),
    );
    _say(
      d,
      true,
      'Offer for ${formatKg(kg)}, pickup ${formatShortDate(d.pickupDate)}.',
      price: price,
      kg: kg,
    );
    _deals.add(d);
    _growerAnswers(d, ask);
    return d;
  }

  /// The sample grower: within ₹1 of [target] confirms; else counters
  /// halfway.
  void _growerAnswers(MarketDeal d, double target) {
    if (d.price >= target - 1) {
      _say(d, false, 'OK, ${formatRupees(d.price)}.');
      _confirm(d);
    } else {
      final mid = _round((d.price + target) / 2);
      d.price = mid;
      d.status = DealStatus.countered;
      _say(d, false, 'I can do ${formatRupees(mid)}.', price: mid, kg: d.kg);
    }
  }

  /// I take the grower's counter; the grower confirms.
  void acceptCounter(String id) {
    final d = _need(id);
    _expect(d, DealStatus.countered);
    d.status = DealStatus.agreed;
    _say(d, true, 'OK, ${formatRupees(d.price)} done.');
    _say(d, false, 'Confirmed.');
    _confirm(d);
  }

  /// I counter the grower's counter.
  void counterBack(String id, double price) {
    final d = _need(id);
    _expect(d, DealStatus.countered);
    if (price >= d.price) {
      throw StateError(
        'Offer less than their ${formatRupees(d.price)}, or accept it.',
      );
    }
    final theirs = d.price;
    d.price = price;
    d.status = DealStatus.offered;
    _say(d, true, 'Can you do ${formatRupees(price)}?', price: price, kg: d.kg);
    _growerAnswers(d, theirs);
  }

  /// I weigh at pickup. Less than agreed needs a reason; the sample grower
  /// agrees, and the purchase goes in Khata and the rubber into My Stock.
  void weigh(String id, double kg, {String? reason}) {
    final d = _need(id);
    _expect(d, DealStatus.confirmed);
    if (kg <= 0 || kg > d.kg + 0.001) {
      throw StateError('Enter up to the ${formatKg(d.kg)} agreed.');
    }
    final less = d.kg - kg > 0.001;
    if (less && (reason == null || reason.isEmpty)) {
      throw StateError('Pick why the weight is less.');
    }
    d.weighedKg = kg;
    d.weighReason = less ? reason : null;
    d.weighedByMe = true;
    _say(
      d,
      true,
      less
          ? 'Weighed ${formatKg(kg)} (${formatKg(d.kg - kg)} less · '
                '${reason!.toLowerCase()}).'
          : 'Weighed ${formatKg(kg)}, as agreed.',
    );
    if (less) _say(d, false, 'OK, ${formatKg(kg)}.');
    final p = PurchaseService.instance.recordPurchase(
      seller: d.otherName,
      productType: d.productType,
      kg: kg,
      rate: d.price,
      dueInDays: d.paymentTerms == 'Within 7 days' ? 7 : 0,
      addToStock: true,
    );
    d.purchaseId = p.id;
    _taken[d.sampleListingId ?? d.id] =
        (_taken[d.sampleListingId ?? d.id] ?? 0) + kg;
    d.status = DealStatus.pickedUp;
    _say(
      d,
      true,
      '${p.purchaseNumber} added to Khata'
      '${p.lotNumber == null ? '' : ' · ${p.lotNumber} in My Stock'}.',
    );
  }

  /// I pay; it goes on the purchase. The sample grower confirms when the
  /// whole amount is paid.
  void markPaid(String id, double amount, String method, {String? ref}) {
    final d = _need(id);
    _expect(d, DealStatus.pickedUp);
    PurchaseService.instance.pay(d.purchaseId!, amount: amount, method: method);
    final owed = PurchaseService.instance.purchases
        .firstWhere((p) => p.id == d.purchaseId)
        .owed;
    d.paidAmount = (d.paidAmount ?? 0) + amount;
    d.paidMethod = method;
    d.paidRef = (ref == null || ref.trim().isEmpty) ? null : ref.trim();
    _say(
      d,
      true,
      'Paid ${formatRupees(amount)} by $method'
      '${d.paidRef == null ? '' : ' · ref ${d.paidRef}'}.',
    );
    if (owed < 0.5) {
      d.status = DealStatus.paid;
      _say(d, false, 'Got it, thank you.');
    } else {
      _say(d, false, 'Got it. ${formatRupees(owed)} still to come.');
    }
  }

  /// I post what I want; sample growers answer straight away.
  WantedPost postWanted({
    required String productType,
    required double kg,
    required double maxPrice,
    required DateTime by,
  }) {
    if (kg <= 0) throw StateError('Enter how much you want.');
    if (maxPrice <= 0) throw StateError('Enter the most you’ll pay per kg.');
    if (_day(by).isBefore(_day(DateTime.now()))) {
      throw StateError('Pick a day from today on.');
    }
    // A share of the kg, in tens, at least 10.
    double part(double share) {
      final tens = ((kg * share) / 10).roundToDouble();
      return (tens < 1 ? 1.0 : tens) * 10;
    }

    final w = WantedPost(
      id: 'W${++_lastWanted}',
      productType: productType,
      kg: kg,
      maxPrice: maxPrice,
      by: _day(by),
      postedAt: DateTime.now(),
      responses: [
        for (final (i, share, cut) in const [
          (0, 0.42, 0.0),
          (1, 0.3, 2.0),
          (2, 0.1, 1.0),
        ])
          WantedResponse(
            growerName: _responders[i].$1,
            place: _responders[i].$2,
            km: _responders[i].$3,
            kg: part(share),
            price: maxPrice - cut,
          ),
      ],
    );
    _wanted.add(w);
    return w;
  }

  /// I accept a grower's answer: the grower confirms, so the deal is made.
  MarketDeal acceptResponse(String wantedId, int index) {
    final w = wantedById(wantedId);
    if (w == null) throw StateError('Post not found.');
    if (index < 0 || index >= w.responses.length) {
      throw StateError('Answer not found.');
    }
    final r = w.responses[index];
    if (r.dealId != null) throw StateError('Already accepted.');
    final now = DateTime.now();
    final d = MarketDeal(
      id: 'deal${_lastDeal + 1}',
      number: _nextNumber(),
      mySide: MarketSide.buying,
      productType: w.productType,
      wantedId: w.id,
      otherName: r.growerName,
      otherAlias: 'Grower in ${r.place}',
      otherPlace: r.place,
      otherKm: r.km,
      otherVerified: true,
      otherTrust: 'Answered your post',
      askPrice: r.price,
      price: r.price,
      kg: r.kg,
      pickupDate: _day(now).add(const Duration(days: 2)),
      status: DealStatus.agreed,
      paymentTerms: 'On pickup',
      createdAt: now,
    );
    _say(
      d,
      false,
      'I can give ${formatKg(r.kg)} for your post.',
      price: r.price,
      kg: r.kg,
    );
    _say(d, true, 'Accepted.');
    _confirm(d);
    r.dealId = d.id;
    _deals.add(d);
    return d;
  }

  void closeWanted(String wantedId) {
    final w = wantedById(wantedId);
    if (w == null) throw StateError('Post not found.');
    w.closed = true;
  }

  // ---------------------------------------------------------------------------
  // Both sides

  /// Stars (1–5) and tags for the other side, once paid.
  void rate(String id, int stars, List<String> tags) {
    final d = _need(id);
    _expect(d, DealStatus.paid);
    if (stars < 1 || stars > 5) throw StateError('Pick 1 to 5 stars.');
    d.myStars = stars;
    d.myTags = List.of(tags);
  }

  /// Cancel before pickup. When I'm selling, a listing made for a wanted
  /// post is closed too; other listings stay live for new buyers.
  void cancel(String id, String reason) {
    final d = _need(id);
    if (!d.canCancel) {
      throw StateError('It’s picked up already, so it can’t be cancelled.');
    }
    if (reason.trim().isEmpty) throw StateError('Pick a reason.');
    final late =
        d.status == DealStatus.confirmed &&
        !d.pickupDate.isAfter(DateTime.now().add(const Duration(days: 1)));
    d.status = DealStatus.cancelled;
    d.cancelReason = reason;
    d.cancelledByMe = true;
    _say(d, true, 'Cancelled: $reason${late ? ' (late cancel)' : ''}.');
    if (d.isSelling && d.wantedId != null && d.listingId != null) {
      final l = GrowerInventoryService.instance.listingById(d.listingId!);
      if (l != null && l.status == ListingStatus.active) {
        GrowerInventoryService.instance.cancelListing(d.listingId!);
      }
    }
    if (d.wantedId != null && !d.isSelling) {
      for (final r
          in wantedById(d.wantedId!)?.responses ?? <WantedResponse>[]) {
        if (r.dealId == d.id) r.dealId = null;
      }
    }
  }

  // ---------------------------------------------------------------------------
  // JSON

  static Json _messageToJson(DealMessage m) => {
    'me': m.fromMe,
    'text': m.text,
    'at': m.at.toIso8601String(),
    if (m.price != null) 'price': m.price,
    if (m.kg != null) 'kg': m.kg,
  };

  static DealMessage _messageFromJson(Json j) => DealMessage(
    fromMe: readBool(j['me']),
    text: readStr(j['text']),
    at: readDate(j['at']),
    price: j['price'] is num ? readNum(j['price']) : null,
    kg: j['kg'] is num ? readNum(j['kg']) : null,
  );

  static Json _dealToJson(MarketDeal d) => {
    'id': d.id,
    'number': d.number,
    'side': d.mySide.name,
    'product': d.productType,
    'listing': d.listingId,
    'sample': d.sampleListingId,
    'wanted': d.wantedId,
    'name': d.otherName,
    'alias': d.otherAlias,
    'place': d.otherPlace,
    'km': d.otherKm,
    'verified': d.otherVerified,
    'trust': d.otherTrust,
    'ask': d.askPrice,
    'price': d.price,
    'kg': d.kg,
    'pickup': d.pickupDate.toIso8601String(),
    'status': d.status.name,
    'terms': d.paymentTerms,
    'messages': [for (final m in d.messages) _messageToJson(m)],
    'weighed': d.weighedKg,
    'weighReason': d.weighReason,
    'weighedByMe': d.weighedByMe,
    'sale': d.saleId,
    'purchase': d.purchaseId,
    'paid': d.paidAmount,
    'method': d.paidMethod,
    'ref': d.paidRef,
    'stars': d.myStars,
    'tags': d.myTags,
    'cancel': d.cancelReason,
    'cancelledByMe': d.cancelledByMe,
    'created': d.createdAt.toIso8601String(),
  };

  static MarketDeal _dealFromJson(Json j) => MarketDeal(
    id: readStr(j['id']),
    number: readStr(j['number']),
    mySide: readEnum(MarketSide.values, j['side'], MarketSide.selling),
    productType: readStr(j['product']),
    listingId: readStrOrNull(j['listing']),
    sampleListingId: readStrOrNull(j['sample']),
    wantedId: readStrOrNull(j['wanted']),
    otherName: readStr(j['name']),
    otherAlias: readStr(j['alias']),
    otherPlace: readStr(j['place']),
    otherKm: readNum(j['km']),
    otherVerified: readBool(j['verified']),
    otherTrust: readStr(j['trust']),
    askPrice: readNum(j['ask']),
    price: readNum(j['price']),
    kg: readNum(j['kg']),
    pickupDate: readDate(j['pickup']),
    status: readEnum(DealStatus.values, j['status'], DealStatus.cancelled),
    paymentTerms: readStr(j['terms'], 'On pickup'),
    messages: readList(j['messages']).map(_messageFromJson).toList(),
    weighedKg: j['weighed'] is num ? readNum(j['weighed']) : null,
    weighReason: readStrOrNull(j['weighReason']),
    weighedByMe: readBool(j['weighedByMe']),
    saleId: readStrOrNull(j['sale']),
    purchaseId: readStrOrNull(j['purchase']),
    paidAmount: j['paid'] is num ? readNum(j['paid']) : null,
    paidMethod: readStrOrNull(j['method']),
    paidRef: readStrOrNull(j['ref']),
    myStars: j['stars'] is num ? readInt(j['stars']) : null,
    myTags: readStrings(j['tags']),
    cancelReason: readStrOrNull(j['cancel']),
    cancelledByMe: readBool(j['cancelledByMe']),
    createdAt: readDate(j['created']),
  );

  static Json _wantedToJson(WantedPost w) => {
    'id': w.id,
    'product': w.productType,
    'kg': w.kg,
    'max': w.maxPrice,
    'by': w.by.toIso8601String(),
    'posted': w.postedAt.toIso8601String(),
    'closed': w.closed,
    'responses': [
      for (final r in w.responses)
        {
          'name': r.growerName,
          'place': r.place,
          'km': r.km,
          'kg': r.kg,
          'price': r.price,
          'deal': r.dealId,
        },
    ],
  };

  static WantedPost _wantedFromJson(Json j) => WantedPost(
    id: readStr(j['id']),
    productType: readStr(j['product']),
    kg: readNum(j['kg']),
    maxPrice: readNum(j['max']),
    by: readDate(j['by']),
    postedAt: readDate(j['posted']),
    closed: readBool(j['closed']),
    responses: [
      for (final r in readList(j['responses']))
        WantedResponse(
          growerName: readStr(r['name']),
          place: readStr(r['place']),
          km: readNum(r['km']),
          kg: readNum(r['kg']),
          price: readNum(r['price']),
          dealId: readStrOrNull(r['deal']),
        ),
    ],
  );
}
