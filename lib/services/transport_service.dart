import '../core/storage/codecs.dart';
import '../models/transport_trip.dart';
import 'purchase_service.dart';
import 'sales_service.dart';

/// RubberLink Express: on-demand transport between parties. Trips and places
/// are saved on the device by AppStorage; vehicles, distances and drivers are
/// samples. A real service would match a
/// driver and move the trip along from its own side.
class TransportService {
  TransportService._();

  static final TransportService instance = TransportService._();

  static const home = 'My farm';
  static const homeLine = 'My farm, Mohanpur';

  static const vehicles = [
    TransportVehicle(
      key: 'bike',
      name: 'Bike with carrier',
      short: 'Bike',
      capacityKg: 100,
      baseFare: 60,
      perKm: 6,
      etaMinutes: 5,
    ),
    TransportVehicle(
      key: 'erick',
      name: 'E-rickshaw / auto',
      short: 'E-rickshaw',
      capacityKg: 300,
      baseFare: 150,
      perKm: 15,
      etaMinutes: 8,
    ),
    TransportVehicle(
      key: 'pickup',
      name: 'Pickup (small)',
      short: 'Pickup',
      capacityKg: 750,
      baseFare: 290,
      perKm: 20,
      etaMinutes: 15,
    ),
    TransportVehicle(
      key: 'truck',
      name: 'Mini truck',
      short: 'Mini truck',
      capacityKg: 2000,
      baseFare: 480,
      perKm: 40,
      etaMinutes: 40,
    ),
  ];

  static const whenOptions = ['Now', 'Today 3–6 PM', 'Tomorrow AM'];

  /// Rough weight bands for goods that aren't weighed rubber.
  static const weightBands = [
    ('Under 50 kg', 40.0),
    ('50–300 kg', 200.0),
    ('300–750 kg', 500.0),
    ('Over 750 kg', 1000.0),
  ];

  static const _drivers = ['Sanjib K.', 'Bikash D.', 'Rahul M.'];

  // Sample places and shared trucks the app starts with.
  static const _startPlaces = [
    TransportPlace(name: 'Agartala market', kind: 'Market', km: 18),
    TransportPlace(name: 'Krishi Kendra', kind: 'Shop', km: 9),
    TransportPlace(name: 'RPS centre, Bishalgarh', kind: 'Market', km: 7),
  ];
  static const _startShared = [
    SharedTrip(
      id: 'sh1',
      to: 'Agartala market',
      time: '4 PM',
      going: 2,
      fare: 260,
    ),
  ];

  final List<TransportPlace> _places = [..._startPlaces];
  final List<TransportTrip> _trips = [];
  final Set<String> _noTransport = {};
  final List<SharedTrip> _shared = [..._startShared];
  int _lastNumber = 0;

  // ---------------------------------------------------------------------------
  // Saving on the device

  Json exportState() => {
    'places': [for (final p in _places) placeToJson(p)],
    'trips': [for (final t in _trips) tripToJson(t)],
    'noTransport': _noTransport.toList(),
    'shared': [for (final s in _shared) sharedToJson(s)],
    'last': _lastNumber,
  };

  void importState(Json j) {
    _places
      ..clear()
      ..addAll(
        j['places'] is List
            ? readList(j['places']).map(placeFromJson)
            : _startPlaces,
      );
    _trips
      ..clear()
      ..addAll(readList(j['trips']).map(tripFromJson));
    _noTransport
      ..clear()
      ..addAll(readStrings(j['noTransport']));
    _shared
      ..clear()
      ..addAll(
        j['shared'] is List
            ? readList(j['shared']).map(sharedFromJson)
            : _startShared,
      );
    _lastNumber = readInt(j['last']);
  }

  /// Back to how the app starts: sample places and shared truck, no trips.
  void clearAll() {
    _places
      ..clear()
      ..addAll(_startPlaces);
    _trips.clear();
    _noTransport.clear();
    _shared
      ..clear()
      ..addAll(_startShared);
    _lastNumber = 0;
  }

  // ---------------------------------------------------------------------------
  // Vehicles and fares

  static TransportVehicle vehicleByKey(String key) =>
      vehicles.firstWhere((v) => v.key == key, orElse: () => vehicles[1]);

  /// Smallest vehicle that carries [kg], or null when nothing does.
  static TransportVehicle? bestVehicleFor(double kg) {
    for (final v in vehicles) {
      if (v.capacityKg >= kg) return v;
    }
    return null;
  }

  /// Sample fare, rounded to ₹10.
  static double fareFor(TransportVehicle v, double km) =>
      ((v.baseFare + v.perKm * km) / 10).round() * 10.0;

  // ---------------------------------------------------------------------------
  // Places

  /// Saved places plus every buyer and seller from the Khata.
  List<TransportPlace> get places {
    final out = [..._places];
    bool known(String name) =>
        out.any((p) => p.name.toLowerCase() == name.toLowerCase());
    for (final b in SalesService.instance.buyers) {
      if (!known(b)) {
        out.add(TransportPlace(name: b, kind: 'Buyer', km: _guessKm(b)));
      }
    }
    for (final s in PurchaseService.instance.sellers) {
      if (!known(s)) {
        out.add(TransportPlace(name: s, kind: 'Seller', km: _guessKm(s)));
      }
    }
    return out;
  }

  TransportPlace addPlace(String name) {
    final clean = name.trim();
    if (clean.isEmpty) throw StateError('Type the place name.');
    for (final p in places) {
      if (p.name.toLowerCase() == clean.toLowerCase()) return p;
    }
    final place = TransportPlace(
      name: clean,
      kind: 'Place',
      km: _guessKm(clean),
    );
    _places.add(place);
    return place;
  }

  /// A steady sample distance for a party until real locations exist.
  static double _guessKm(String name) =>
      5 + (name.toLowerCase().codeUnits.fold<int>(0, (t, c) => t + c) % 20);

  double kmFromHome(String name) {
    if (name == home) return 0;
    for (final p in places) {
      if (p.name == name) return p.km;
    }
    return _guessKm(name);
  }

  /// Distance between two parties (an estimate).
  double kmBetween(String from, String to) {
    final a = kmFromHome(from);
    final b = kmFromHome(to);
    if (a == 0 || b == 0) return a > b ? a : b;
    return (a - b).abs() + 6;
  }

  // ---------------------------------------------------------------------------
  // Orders to move (sales and purchases from the Khata)

  String? _tripRefFor(String id) {
    for (final t in _trips) {
      if (t.saleId == id || t.purchaseId == id) return t.id;
    }
    return null;
  }

  /// Sales from the last 30 days still to go out, and purchases still to
  /// come in, oldest first.
  List<MoveOrder> get ordersToMove {
    final since = DateTime.now().subtract(const Duration(days: 30));
    final out = <MoveOrder>[
      for (final s in SalesService.instance.sales)
        if (s.date.isAfter(since) &&
            !_noTransport.contains(s.id) &&
            _tripRefFor(s.id) == null)
          MoveOrder(
            id: s.id,
            isSale: true,
            ref: s.saleNumber,
            from: home,
            to: s.buyer,
            productType: s.productType,
            kg: s.kg,
            date: s.date,
          ),
      for (final p in PurchaseService.instance.purchases)
        if (p.date.isAfter(since) &&
            !_noTransport.contains(p.id) &&
            _tripRefFor(p.id) == null)
          MoveOrder(
            id: p.id,
            isSale: false,
            ref: p.purchaseNumber,
            from: p.seller,
            to: home,
            productType: p.productType,
            kg: p.kg,
            date: p.date,
          ),
    ];
    out.sort((a, b) => a.date.compareTo(b.date));
    return out;
  }

  /// The buyer collects it, or it's moved some other way.
  void markNoTransport(String orderId) => _noTransport.add(orderId);

  // ---------------------------------------------------------------------------
  // Trips

  List<TransportTrip> get trips =>
      _trips.toList()..sort((a, b) => b.bookedAt.compareTo(a.bookedAt));

  List<TransportTrip> get activeTrips =>
      trips.where((t) => !t.isDelivered).toList();

  List<TransportTrip> get pastTrips =>
      trips.where((t) => t.isDelivered).toList();

  TransportTrip? tripById(String id) {
    for (final t in _trips) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Delivered trips whose fare I paid: these are Khata transport expenses.
  List<TransportTrip> get transportExpenses =>
      _trips.where((t) => t.isMyExpense).toList();

  TransportTrip book({
    required String from,
    required String to,
    required MoveKind kind,
    required String what,
    required double kg,
    bool approxKg = false,
    required String vehicleKey,
    required FarePayer payer,
    required String when,
    MoveOrder? order,
  }) {
    if (from == to) throw StateError('Pickup and drop must be different.');
    final vehicle = vehicleByKey(vehicleKey);
    if (vehicle.capacityKg < kg) {
      throw StateError(
        '${vehicle.short} carries up to ${vehicle.capacityKg.round()} kg.',
      );
    }
    final km = kmBetween(from, to);
    final n = ++_lastNumber;
    final trip = TransportTrip(
      id: 'trp$n',
      tripNumber: 'TRP-${n.toString().padLeft(4, '0')}',
      bookedAt: DateTime.now(),
      from: from,
      to: to,
      km: km,
      kind: kind,
      what: what,
      kg: kg,
      approxKg: approxKg,
      vehicleKey: vehicleKey,
      fare: fareFor(vehicle, km),
      payer: payer,
      when: when,
      driver: _drivers[n % _drivers.length],
      saleId: order != null && order.isSale ? order.id : null,
      purchaseId: order != null && !order.isSale ? order.id : null,
      orderRef: order?.ref,
    );
    _trips.add(trip);
    return trip;
  }

  TransportTrip _replace(TransportTrip updated) {
    _trips[_trips.indexWhere((t) => t.id == updated.id)] = updated;
    return updated;
  }

  /// Moves the trip one step on, as the driver would (demo).
  TransportTrip advance(String id) {
    final t = tripById(id)!;
    if (t.isDelivered) return t;
    final next = TripStep.values[t.step.index + 1];
    return _replace(
      t.copyWith(
        step: next,
        deliveredAt: next == TripStep.delivered ? DateTime.now() : null,
      ),
    );
  }

  /// Cancels before loading. The order goes back to Orders to move.
  void cancel(String id) {
    final t = tripById(id)!;
    if (t.step.index >= TripStep.loaded.index) {
      throw StateError('The goods are already loaded.');
    }
    _trips.removeWhere((x) => x.id == id);
  }

  // ---------------------------------------------------------------------------
  // Shared trucks

  List<SharedTrip> get shared => List.unmodifiable(_shared);

  SharedTrip join(String id) {
    final i = _shared.indexWhere((s) => s.id == id);
    return _shared[i] = _shared[i].join();
  }
}
