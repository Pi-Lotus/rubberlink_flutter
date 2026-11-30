import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/core/storage/app_storage.dart';
import 'package:rubberlink_flutter/core/storage/codecs.dart';
import 'package:rubberlink_flutter/models/sale.dart';
import 'package:rubberlink_flutter/models/sell_listing.dart';
import 'package:rubberlink_flutter/models/stock_entry.dart';
import 'package:rubberlink_flutter/models/tapper.dart';
import 'package:rubberlink_flutter/models/transport_trip.dart';
import 'package:rubberlink_flutter/services/account_service.dart';
import 'package:rubberlink_flutter/services/grower_inventory_service.dart';
import 'package:rubberlink_flutter/services/purchase_service.dart';
import 'package:rubberlink_flutter/services/sales_service.dart';
import 'package:rubberlink_flutter/services/tapper_service.dart';
import 'package:rubberlink_flutter/services/transport_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Through real JSON text, as it is stored on the device.
Json roundTrip(Json j) =>
    Map<String, dynamic>.from(jsonDecode(jsonEncode(j)) as Map);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('each model comes back the same', () {
    test('stock lot with adjustments', () {
      final s = StockEntry(
        stockId: 's1',
        lotNumber: 'LOT-0001',
        productType: 'RSS 4',
        quantity: 120.5,
        soldQuantity: 20,
        productionDate: DateTime(2026, 11, 2),
        dateRecorded: DateTime(2026, 11, 3, 9, 30),
        source: StockSource.purchased,
        remarks: 'Bought from X',
        adjustments: [
          StockAdjustment(
            amount: -2.5,
            reason: 'Drying loss',
            date: DateTime(2026, 11, 5),
          ),
        ],
      );
      final back = stockFromJson(roundTrip(stockToJson(s)));
      expect(back.lotNumber, 'LOT-0001');
      expect(back.quantity, 120.5);
      expect(back.source, StockSource.purchased);
      expect(back.remarks, 'Bought from X');
      expect(back.adjustments.single.amount, -2.5);
      expect(back.currentQuantity, s.currentQuantity);
      expect(back.dateRecorded, s.dateRecorded);
    });

    test('listing with terms', () {
      final l = SellListing(
        listingId: 'l1',
        listingNumber: 'LST-0003',
        productType: 'RSS 4',
        allocations: const [StockAllocation(stockId: 's1', quantity: 50)],
        listedQuantity: 50,
        askingPrice: 186,
        listedAt: DateTime(2026, 11, 4),
        status: ListingStatus.completed,
        completedAt: DateTime(2026, 11, 6),
        terms: ListingTerms(
          availableFrom: DateTime(2026, 11, 4, 9),
          availableUntil: DateTime(2026, 11, 11, 18),
          delivery: DeliveryOption.iDeliver,
          paymentTiming: PaymentTiming.within7Days,
          paymentMethods: const {'UPI'},
          notes: 'Morning only',
        ),
      );
      final back = listingFromJson(roundTrip(listingToJson(l)));
      expect(back.listingNumber, 'LST-0003');
      expect(back.status, ListingStatus.completed);
      expect(back.allocations.single.quantity, 50);
      expect(back.terms!.delivery, DeliveryOption.iDeliver);
      expect(back.terms!.paymentTiming, PaymentTiming.within7Days);
      expect(back.terms!.paymentMethods, {'UPI'});
      expect(back.terms!.notes, 'Morning only');
    });

    test('sale with payments and a cut', () {
      final s = Sale(
        id: 'x1',
        saleNumber: 'S-0007',
        date: DateTime(2026, 11, 10),
        buyer: 'Ratan Traders',
        productType: 'RSS 4',
        kg: 170,
        rate: 186,
        deductions: const [
          SaleDeduction(kind: DeductionKind.kg, reason: 'Moisture', amount: 2),
          SaleDeduction(
            kind: DeductionKind.money,
            reason: 'Commission',
            amount: 300,
          ),
        ],
        dueDate: DateTime(2026, 11, 17),
        payments: [
          SalePayment(
            date: DateTime(2026, 11, 10),
            amount: 10000,
            method: 'UPI',
          ),
        ],
      );
      final back = saleFromJson(roundTrip(saleToJson(s)));
      expect(back.saleNumber, 'S-0007');
      expect(back.net, s.net);
      expect(back.paidKg, 168);
      expect(back.deductions.first.kind, DeductionKind.kg);
      expect(back.deductions.last.reason, 'Commission');
      expect(back.due, s.due);
      expect(back.payments.single.method, 'UPI');
    });

    test('tapper wages', () {
      final e = TapperEntry(
        id: 'e1',
        tapperId: 't1',
        kind: TapperEntryKind.wages,
        amount: 1200,
        date: DateTime(2026, 11, 8),
        days: 3,
      );
      final back = tapperEntryFromJson(roundTrip(tapperEntryToJson(e)));
      expect(back.kind, TapperEntryKind.wages);
      expect(back.days, 3);
      expect(back.amount, 1200);
    });

    test('express trip', () {
      final t = TransportTrip(
        id: 'trp4',
        tripNumber: 'TRP-0004',
        bookedAt: DateTime(2026, 11, 12, 10),
        from: 'My farm',
        to: 'Ratan Traders',
        km: 18,
        kind: MoveKind.rubber,
        what: 'RSS 4 · 170 kg',
        kg: 170,
        vehicleKey: 'erick',
        fare: 420,
        payer: FarePayer.buyer,
        when: 'Now',
        step: TripStep.delivered,
        driver: 'Sanjib K.',
        deliveredAt: DateTime(2026, 11, 12, 11),
        saleId: 'x1',
        orderRef: 'S-0007',
      );
      final back = tripFromJson(roundTrip(tripToJson(t)));
      expect(back.tripNumber, 'TRP-0004');
      expect(back.payer, FarePayer.buyer);
      expect(back.isDelivered, isTrue);
      expect(back.saleId, 'x1');
    });

    test('odd or missing fields fall back instead of failing', () {
      final back = tripFromJson({'step': 'flying', 'payer': 42});
      expect(back.step, TripStep.finding);
      expect(back.payer, FarePayer.me);
      expect(back.vehicleKey, 'erick');
    });
  });

  group('AppStorage', () {
    tearDown(() async {
      await AppStorage.instance.clearAll();
      AppStorage.instance.dispose();
    });

    test('saves, and loads back after a restart', () async {
      SharedPreferences.setMockInitialValues({});
      await AppStorage.instance.init();

      final sale = SalesService.instance.recordOutsideSale(
        buyer: 'Saved Buyer',
        productType: 'RSS 4',
        kg: 50,
        rate: 180,
      );
      final tapper = TapperService.instance.addTapper(name: 'Saved Tapper');
      await AppStorage.instance.saveNow();

      // A "restart": empty the services, then load from the device.
      SalesService.instance.clearAll();
      TapperService.instance.clearAll();
      expect(SalesService.instance.sales, isEmpty);
      AppStorage.instance.dispose();
      await AppStorage.instance.init();

      expect(SalesService.instance.saleById(sale.id)!.buyer, 'Saved Buyer');
      expect(
        TapperService.instance.tapperById(tapper.id)!.name,
        'Saved Tapper',
      );

      // Numbering carries on after a restart.
      final next = SalesService.instance.recordOutsideSale(
        buyer: 'Saved Buyer',
        productType: 'RSS 4',
        kg: 10,
        rate: 180,
      );
      expect(next.saleNumber, isNot(sale.saleNumber));
    });

    test('a damaged slot starts empty, the others still load', () async {
      SharedPreferences.setMockInitialValues({
        'rubberlink.sales': 'not json at all',
        'rubberlink.purchases': jsonEncode({
          'v': 1,
          'data': {
            'purchases': [],
            'sellers': ['Kept Seller'],
            'last': 4,
          },
        }),
      });
      await AppStorage.instance.init();
      expect(SalesService.instance.sales, isEmpty);
      expect(PurchaseService.instance.sellers, ['Kept Seller']);
    });

    test('each number keeps its own books on the phone', () async {
      SharedPreferences.setMockInitialValues({});
      await AppStorage.instance.init();
      final accounts = AccountService.instance;
      const place = ['Tripura', 'West Tripura', 'Jirania', 'Jirania'];

      final a = accounts.create(
        phone: '9000000001',
        role: UserRole.grower,
        name: 'Grower A',
        place: place,
      );
      SalesService.instance.recordOutsideSale(
        buyer: 'A Buyer',
        productType: 'RSS 4',
        kg: 50,
        rate: 180,
      );
      accounts.signOut();

      // A second number signs up on the same phone: empty books.
      accounts.create(
        phone: '9000000002',
        role: UserRole.dealer,
        name: 'Dealer B',
        place: place,
      );
      expect(AppStorage.instance.owner, '9000000002');
      expect(SalesService.instance.sales, isEmpty);
      TapperService.instance.addTapper(name: 'B Tapper');
      accounts.signOut();

      // A signs back in: A's books, not B's.
      accounts.useAccount(a);
      expect(SalesService.instance.sales.single.buyer, 'A Buyer');
      expect(TapperService.instance.tappers, isEmpty);

      // And after a restart, still A's.
      await AppStorage.instance.saveNow();
      AppStorage.instance.dispose();
      SalesService.instance.clearAll();
      await AppStorage.instance.init();
      expect(SalesService.instance.sales.single.buyer, 'A Buyer');
    });

    test('books saved before go to the account on the phone', () async {
      SharedPreferences.setMockInitialValues({
        'rubberlink.account': jsonEncode({
          'v': 1,
          'data': {
            'signedIn': true,
            'account': {
              'phone': '9000000001',
              'role': 'grower',
              'name': 'Grower A',
              'place': ['Tripura', 'West Tripura', 'Jirania', 'Jirania'],
            },
          },
        }),
        'rubberlink.purchases': jsonEncode({
          'v': 1,
          'data': {
            'purchases': [],
            'sellers': ['Old Seller'],
            'last': 4,
          },
        }),
      });
      await AppStorage.instance.init();
      expect(PurchaseService.instance.sellers, ['Old Seller']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('rubberlink.purchases'), isNull);
      expect(prefs.getString('rubberlink.9000000001.purchases'), isNotNull);
    });

    test('Clear all data empties everything and the device', () async {
      SharedPreferences.setMockInitialValues({});
      await AppStorage.instance.init();
      SalesService.instance.recordOutsideSale(
        buyer: 'Gone Buyer',
        productType: 'RSS 4',
        kg: 5,
        rate: 180,
      );
      await AppStorage.instance.saveNow();

      await AppStorage.instance.clearAll();
      expect(SalesService.instance.sales, isEmpty);
      expect(GrowerInventoryService.instance.stockEntries, isEmpty);
      expect(TransportService.instance.trips, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('rubberlink.sales'), isNull);
    });
  });
}
