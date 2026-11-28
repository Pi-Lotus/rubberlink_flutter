import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/models/transport_trip.dart';
import 'package:rubberlink_flutter/services/purchase_service.dart';
import 'package:rubberlink_flutter/services/sales_service.dart';
import 'package:rubberlink_flutter/services/transport_service.dart';

void main() {
  final service = TransportService.instance;

  TransportTrip bookParcel({FarePayer payer = FarePayer.me, double kg = 40}) =>
      service.book(
        from: TransportService.home,
        to: 'Krishi Kendra',
        kind: MoveKind.supplies,
        what: 'Fertiliser, 2 bags',
        kg: kg,
        approxKg: true,
        vehicleKey: 'bike',
        payer: payer,
        when: 'Now',
      );

  void deliver(TransportTrip t) {
    while (!service.tripById(t.id)!.isDelivered) {
      service.advance(t.id);
    }
  }

  group('vehicles and fares', () {
    test('smallest vehicle that carries the load is picked', () {
      expect(TransportService.bestVehicleFor(80)!.key, 'bike');
      expect(TransportService.bestVehicleFor(170)!.key, 'erick');
      expect(TransportService.bestVehicleFor(600)!.key, 'pickup');
      expect(TransportService.bestVehicleFor(1500)!.key, 'truck');
      expect(TransportService.bestVehicleFor(5000), isNull);
    });

    test('fare is base + per km, rounded to ₹10', () {
      final erick = TransportService.vehicleByKey('erick');
      // 150 + 15 × 18 = 420
      expect(TransportService.fareFor(erick, 18), 420);
      // 150 + 15 × 7 = 255 → 260
      expect(TransportService.fareFor(erick, 7), 260);
    });
  });

  group('trips', () {
    test('a new trip starts looking for a driver', () {
      final t = bookParcel();
      expect(t.step, TripStep.finding);
      expect(t.tripNumber, startsWith('TRP-'));
      expect(service.activeTrips.any((x) => x.id == t.id), isTrue);
    });

    test('a vehicle too small for the load is refused', () {
      expect(() => bookParcel(kg: 500), throwsStateError);
    });

    test('pickup and drop must differ', () {
      expect(
        () => service.book(
          from: 'Krishi Kendra',
          to: 'Krishi Kendra',
          kind: MoveKind.other,
          what: 'Box',
          kg: 10,
          vehicleKey: 'bike',
          payer: FarePayer.me,
          when: 'Now',
        ),
        throwsStateError,
      );
    });

    test('delivered trip I paid for becomes a Khata transport expense', () {
      final t = bookParcel();
      expect(service.transportExpenses.any((x) => x.id == t.id), isFalse);
      deliver(t);
      final done = service.tripById(t.id)!;
      expect(done.isDelivered, isTrue);
      expect(done.deliveredAt, isNotNull);
      expect(service.transportExpenses.any((x) => x.id == t.id), isTrue);
      expect(service.pastTrips.any((x) => x.id == t.id), isTrue);
    });

    test('a trip someone else pays for stays out of the Khata', () {
      final t = bookParcel(payer: FarePayer.buyer);
      deliver(t);
      expect(service.transportExpenses.any((x) => x.id == t.id), isFalse);
    });

    test('cancel works before loading, not after', () {
      final early = bookParcel();
      service.cancel(early.id);
      expect(service.tripById(early.id), isNull);

      final late = bookParcel();
      service.advance(late.id); // driver on the way
      service.advance(late.id); // loaded
      expect(() => service.cancel(late.id), throwsStateError);
    });
  });

  group('orders to move', () {
    test('a sale and a purchase show up, and leave once booked', () {
      final sale = SalesService.instance.recordOutsideSale(
        buyer: 'Test Buyer',
        productType: 'RSS 4',
        kg: 170,
        rate: 186,
      );
      final buy = PurchaseService.instance.recordPurchase(
        seller: 'Test Seller',
        productType: 'RSS 5',
        kg: 120,
        rate: 180,
        addToStock: false,
      );

      final orders = service.ordersToMove;
      final saleOrder = orders.firstWhere((o) => o.id == sale.id);
      expect(saleOrder.isSale, isTrue);
      expect(saleOrder.from, TransportService.home);
      expect(saleOrder.to, 'Test Buyer');
      final buyOrder = orders.firstWhere((o) => o.id == buy.id);
      expect(buyOrder.isSale, isFalse);
      expect(buyOrder.to, TransportService.home);

      // Booking moves the sale out of Orders to move.
      service.book(
        from: saleOrder.from,
        to: saleOrder.to,
        kind: MoveKind.rubber,
        what: 'RSS 4 · 170 kg',
        kg: saleOrder.kg,
        vehicleKey: 'erick',
        payer: FarePayer.buyer,
        when: 'Now',
        order: saleOrder,
      );
      expect(service.ordersToMove.any((o) => o.id == sale.id), isFalse);

      // "Seller delivers" takes the purchase off the list too.
      service.markNoTransport(buy.id);
      expect(service.ordersToMove.any((o) => o.id == buy.id), isFalse);
    });

    test('buyers and sellers from the Khata become places', () {
      final names = service.places.map((p) => p.name).toList();
      expect(names, containsAll(['Test Buyer', 'Test Seller']));
    });
  });
}
