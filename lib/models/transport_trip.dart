/// A vehicle size Express can send.
class TransportVehicle {
  final String key;
  final String name;
  final String short;
  final double capacityKg;
  final double baseFare;
  final double perKm;

  /// Minutes away (sample).
  final int etaMinutes;

  const TransportVehicle({
    required this.key,
    required this.name,
    required this.short,
    required this.capacityKg,
    required this.baseFare,
    required this.perKm,
    required this.etaMinutes,
  });
}

/// A saved place or party that goods go to or come from.
class TransportPlace {
  final String name;

  /// Buyer, Seller, Market, Shop, Place.
  final String kind;

  /// Distance from My farm (an estimate for now).
  final double km;

  const TransportPlace({
    required this.name,
    required this.kind,
    required this.km,
  });
}

/// What kind of goods are moved.
enum MoveKind {
  rubber('Rubber'),
  supplies('Farm supplies'),
  shop('Shop goods'),
  household('Household'),
  other('Anything else');

  final String label;
  const MoveKind(this.label);
}

/// Who pays the driver.
enum FarePayer {
  me('I pay'),
  buyer('Buyer pays'),
  seller('Seller pays');

  final String label;
  const FarePayer(this.label);
}

/// Where a trip is, as the driver moves it along.
enum TripStep {
  finding('Looking for a driver'),
  driverComing('Driver on the way'),
  loaded('Loaded'),
  onRoad('On the road'),
  delivered('Delivered');

  final String label;
  const TripStep(this.label);
}

/// A sale or purchase that needs its rubber moved between two parties.
class MoveOrder {
  /// The sale or purchase id.
  final String id;
  final bool isSale;

  /// S-0001 or P-0001.
  final String ref;
  final String from;
  final String to;
  final String productType;
  final double kg;
  final DateTime date;

  const MoveOrder({
    required this.id,
    required this.isSale,
    required this.ref,
    required this.from,
    required this.to,
    required this.productType,
    required this.kg,
    required this.date,
  });
}

/// One booked trip.
class TransportTrip {
  final String id;

  /// TRP-0001.
  final String tripNumber;
  final DateTime bookedAt;
  final String from;
  final String to;
  final double km;
  final MoveKind kind;

  /// "RSS 4 · 170 kg" or what the grower typed.
  final String what;
  final double kg;

  /// True when the weight is a rough band, not a weighed amount.
  final bool approxKg;
  final String vehicleKey;
  final double fare;
  final FarePayer payer;
  final String when;
  final TripStep step;
  final String driver;
  final DateTime? deliveredAt;

  /// The sale or purchase this trip moves, if any.
  final String? saleId;
  final String? purchaseId;

  /// The order number shown on the trip (S-0001 / P-0001).
  final String? orderRef;

  const TransportTrip({
    required this.id,
    required this.tripNumber,
    required this.bookedAt,
    required this.from,
    required this.to,
    required this.km,
    required this.kind,
    required this.what,
    required this.kg,
    this.approxKg = false,
    required this.vehicleKey,
    required this.fare,
    required this.payer,
    required this.when,
    this.step = TripStep.finding,
    required this.driver,
    this.deliveredAt,
    this.saleId,
    this.purchaseId,
    this.orderRef,
  });

  bool get isDelivered => step == TripStep.delivered;

  /// The fare went into the Khata as a transport expense.
  bool get isMyExpense => isDelivered && payer == FarePayer.me;

  TransportTrip copyWith({TripStep? step, DateTime? deliveredAt}) =>
      TransportTrip(
        id: id,
        tripNumber: tripNumber,
        bookedAt: bookedAt,
        from: from,
        to: to,
        km: km,
        kind: kind,
        what: what,
        kg: kg,
        approxKg: approxKg,
        vehicleKey: vehicleKey,
        fare: fare,
        payer: payer,
        when: when,
        step: step ?? this.step,
        driver: driver,
        deliveredAt: deliveredAt ?? this.deliveredAt,
        saleId: saleId,
        purchaseId: purchaseId,
        orderRef: orderRef,
      );
}

/// A truck already going somewhere today that other growers can join.
class SharedTrip {
  final String id;
  final String to;
  final String time;
  final int going;
  final double fare;
  final bool joined;

  const SharedTrip({
    required this.id,
    required this.to,
    required this.time,
    required this.going,
    required this.fare,
    this.joined = false,
  });

  SharedTrip join() => SharedTrip(
    id: id,
    to: to,
    time: time,
    going: going + 1,
    fare: fare,
    joined: true,
  );
}
