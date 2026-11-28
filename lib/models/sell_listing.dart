enum ListingStatus { active, cancelled, completed, expired }

enum ListingSource { myStock, outsideStock }

class StockAllocation {
  final String stockId;
  final double quantity;

  const StockAllocation({required this.stockId, required this.quantity});
}

enum DeliveryOption { buyerPicksUp, iDeliver, either }

enum PaymentTiming { onPickup, advanceAndBalance, within7Days }

enum ListingVisibility { allBuyers, nearbyOnly, chosenBuyers }

extension DeliveryOptionLabel on DeliveryOption {
  String get label => switch (this) {
    DeliveryOption.buyerPicksUp => 'Buyer picks up',
    DeliveryOption.iDeliver => 'I deliver',
    DeliveryOption.either => 'Either',
  };
}

extension PaymentTimingLabel on PaymentTiming {
  String get label => switch (this) {
    PaymentTiming.onPickup => 'Full payment on pickup',
    PaymentTiming.advanceAndBalance => 'Advance + balance',
    PaymentTiming.within7Days => 'Within 7 days',
  };
}

extension ListingVisibilityLabel on ListingVisibility {
  String get label => switch (this) {
    ListingVisibility.allBuyers => 'All buyers',
    ListingVisibility.nearbyOnly => 'Nearby only',
    ListingVisibility.chosenBuyers => 'Buyers I choose',
  };
}

/// What buyers see about when, where and how the rubber can be bought.
class ListingTerms {
  static const paymentMethodOptions = ['Cash', 'UPI', 'Bank transfer'];
  static const contactOptions = ['In-app chat', 'Call', 'WhatsApp'];

  final DateTime availableFrom;
  final DateTime availableUntil;
  final DeliveryOption delivery;
  final String? location;
  final PaymentTiming paymentTiming;
  final Set<String> paymentMethods;
  final ListingVisibility visibility;
  final Set<String> contactMethods;
  final bool showPhone;
  final String? notes;

  const ListingTerms({
    required this.availableFrom,
    required this.availableUntil,
    this.delivery = DeliveryOption.buyerPicksUp,
    this.location,
    this.paymentTiming = PaymentTiming.onPickup,
    this.paymentMethods = const {'Cash', 'UPI'},
    this.visibility = ListingVisibility.allBuyers,
    this.contactMethods = const {'In-app chat', 'Call'},
    this.showPhone = true,
    this.notes,
  });

  /// Sensible defaults: available from now for one week.
  factory ListingTerms.standard(DateTime now) {
    final from = DateTime(now.year, now.month, now.day, 9);
    return ListingTerms(
      availableFrom: from,
      availableUntil: DateTime(now.year, now.month, now.day + 7, 18),
    );
  }

  ListingTerms copyWith({
    DateTime? availableFrom,
    DateTime? availableUntil,
    DeliveryOption? delivery,
    String? Function()? location,
    PaymentTiming? paymentTiming,
    Set<String>? paymentMethods,
    ListingVisibility? visibility,
    Set<String>? contactMethods,
    bool? showPhone,
    String? Function()? notes,
  }) {
    return ListingTerms(
      availableFrom: availableFrom ?? this.availableFrom,
      availableUntil: availableUntil ?? this.availableUntil,
      delivery: delivery ?? this.delivery,
      location: location != null ? location() : this.location,
      paymentTiming: paymentTiming ?? this.paymentTiming,
      paymentMethods: paymentMethods ?? this.paymentMethods,
      visibility: visibility ?? this.visibility,
      contactMethods: contactMethods ?? this.contactMethods,
      showPhone: showPhone ?? this.showPhone,
      notes: notes != null ? notes() : this.notes,
    );
  }
}

class SellListing {
  /// Internal unique ID.
  final String listingId;

  /// Short ID shown to growers and buyers, e.g. LST-0007.
  final String listingNumber;

  final ListingSource source;
  final String? stockId;
  final String productType;
  final List<StockAllocation> allocations;
  final double listedQuantity;
  final double askingPrice;
  final DateTime listedAt;
  final ListingStatus status;

  /// When the listing was completed (sold). Null until then.
  final DateTime? completedAt;

  /// When the listing was cancelled. Null unless cancelled.
  final DateTime? cancelledAt;

  final ListingTerms? terms;

  const SellListing({
    required this.listingId,
    this.listingNumber = '',
    this.source = ListingSource.myStock,
    this.stockId,
    this.productType = '',
    this.allocations = const [],
    required this.listedQuantity,
    required this.askingPrice,
    required this.listedAt,
    this.status = ListingStatus.active,
    this.completedAt,
    this.cancelledAt,
    this.terms,
  });

  /// Listing number when set, else the internal ID.
  String get displayId => listingNumber.isEmpty ? listingId : listingNumber;

  double get value => listedQuantity * askingPrice;

  SellListing copyWith({
    String? listingNumber,
    String? stockId,
    List<StockAllocation>? allocations,
    ListingStatus? status,
    DateTime? completedAt,
    DateTime? cancelledAt,
  }) {
    return SellListing(
      listingId: listingId,
      listingNumber: listingNumber ?? this.listingNumber,
      source: source,
      stockId: stockId ?? this.stockId,
      productType: productType,
      allocations: allocations ?? this.allocations,
      listedQuantity: listedQuantity,
      askingPrice: askingPrice,
      listedAt: listedAt,
      status: status ?? this.status,
      completedAt: completedAt ?? this.completedAt,
      cancelledAt: cancelledAt ?? this.cancelledAt,
      terms: terms,
    );
  }
}
