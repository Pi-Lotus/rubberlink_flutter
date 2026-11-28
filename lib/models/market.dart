/// Which side of a deal this phone is on.
enum MarketSide { selling, buying }

/// Where a market deal stands. "Grower" and "buyer" are the two sides,
/// whichever of them is this phone.
enum DealStatus {
  /// The buyer's price is on the table; the grower answers.
  offered,

  /// The grower's price is on the table; the buyer answers.
  countered,

  /// The buyer took the grower's price; the grower confirms last.
  agreed,

  /// Deal made; waiting for pickup.
  confirmed,

  /// Weighed at pickup and the weight differs; the other side agrees.
  weighing,

  /// Picked up and booked in Khata; waiting for payment.
  pickedUp,

  /// The buyer says they paid; the grower checks.
  paidMarked,

  /// Paid and done.
  paid,

  cancelled,
}

/// A chat line, or an offer card when [price] is set.
class DealMessage {
  final bool fromMe;
  final String text;
  final DateTime at;
  final double? price;
  final double? kg;

  const DealMessage({
    required this.fromMe,
    required this.text,
    required this.at,
    this.price,
    this.kg,
  });

  bool get isOffer => price != null;
}

/// One deal between a grower and a buyer, from offer to rating.
class MarketDeal {
  final String id;

  /// MD-0001.
  final String number;
  final MarketSide mySide;
  final String productType;

  /// My Sell listing the deal is on (when I'm selling).
  final String? listingId;

  /// The sample listing I'm buying from (when I'm buying).
  final String? sampleListingId;

  /// The wanted post this deal answers, if any.
  final String? wantedId;

  /// The other side: real name (shown once the deal is made), alias
  /// ("Buyer 3") shown before that, place, distance and trust line.
  final String otherName;
  final String otherAlias;
  final String otherPlace;
  final double otherKm;
  final bool otherVerified;
  final String otherTrust;

  /// The listing's asking price.
  final double askPrice;

  /// The price now on the table (the agreed price once confirmed).
  double price;
  double kg;
  DateTime pickupDate;
  DealStatus status;

  /// "On pickup", "Within 7 days"…
  final String paymentTerms;
  final List<DealMessage> messages;

  double? weighedKg;
  String? weighReason;
  bool weighedByMe;

  String? saleId;
  String? purchaseId;

  double? paidAmount;
  String? paidMethod;
  String? paidRef;

  int? myStars;
  List<String> myTags;

  String? cancelReason;
  bool cancelledByMe;
  final DateTime createdAt;

  MarketDeal({
    required this.id,
    required this.number,
    required this.mySide,
    required this.productType,
    this.listingId,
    this.sampleListingId,
    this.wantedId,
    required this.otherName,
    required this.otherAlias,
    required this.otherPlace,
    required this.otherKm,
    this.otherVerified = false,
    this.otherTrust = '',
    required this.askPrice,
    required this.price,
    required this.kg,
    required this.pickupDate,
    required this.status,
    required this.paymentTerms,
    List<DealMessage>? messages,
    this.weighedKg,
    this.weighReason,
    this.weighedByMe = false,
    this.saleId,
    this.purchaseId,
    this.paidAmount,
    this.paidMethod,
    this.paidRef,
    this.myStars,
    List<String>? myTags,
    this.cancelReason,
    this.cancelledByMe = false,
    required this.createdAt,
  }) : messages = messages ?? [],
       myTags = myTags ?? [];

  bool get isSelling => mySide == MarketSide.selling;

  /// Made: confirmed or later, and not cancelled.
  bool get isMade =>
      status.index >= DealStatus.confirmed.index &&
      status != DealStatus.cancelled;

  bool get isOpen =>
      status != DealStatus.cancelled && status != DealStatus.paid;

  /// Can still be cancelled: anything before pickup.
  bool get canCancel => status.index <= DealStatus.confirmed.index;

  /// Buyer names stay hidden from growers until the deal is made.
  String get otherShown => isSelling && !isMade ? otherAlias : otherName;

  double get total => price * kg;

  /// The kg booked in Khata: the agreed weighed kg, else the deal kg.
  double get finalKg => weighedKg ?? kg;
}

/// A listing by another grower, for the buying side of the demo.
class SampleListing {
  final String id;
  final String growerName;
  final String place;
  final double km;
  final String productType;
  final double kg;

  /// Price per kg, as a difference from the market rate.
  final double priceDelta;
  final int daysLeft;
  final String paymentTerms;
  final int deals;

  const SampleListing({
    required this.id,
    required this.growerName,
    required this.place,
    required this.km,
    required this.productType,
    required this.kg,
    required this.priceDelta,
    required this.daysLeft,
    required this.paymentTerms,
    required this.deals,
  });
}

/// A buyer's post saying what they want, for the selling side of the demo.
class SampleWanted {
  final String id;
  final int buyer;
  final String productType;
  final double kg;

  /// Highest price per kg, as a difference from the market rate.
  final double maxDelta;
  final int daysLeft;

  const SampleWanted({
    required this.id,
    required this.buyer,
    required this.productType,
    required this.kg,
    required this.maxDelta,
    required this.daysLeft,
  });
}

/// A grower's answer to my wanted post.
class WantedResponse {
  final String growerName;
  final String place;
  final double km;
  final double kg;
  final double price;
  String? dealId;

  WantedResponse({
    required this.growerName,
    required this.place,
    required this.km,
    required this.kg,
    required this.price,
    this.dealId,
  });
}

/// What I want to buy, posted for growers to see.
class WantedPost {
  final String id;
  final String productType;
  final double kg;
  final double maxPrice;
  final DateTime by;
  final DateTime postedAt;
  bool closed;
  final List<WantedResponse> responses;

  WantedPost({
    required this.id,
    required this.productType,
    required this.kg,
    required this.maxPrice,
    required this.by,
    required this.postedAt,
    this.closed = false,
    required this.responses,
  });

  double get offeredKg => responses.fold<double>(0, (t, r) => t + r.kg);
}
