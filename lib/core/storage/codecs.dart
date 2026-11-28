// Turns the app's data into plain JSON maps and back, for saving on the
// device. Reading is forgiving: a missing or odd field falls back to a
// sensible default instead of failing, so older saved data still loads.

import '../../models/expense.dart';
import '../../models/purchase.dart';
import '../../models/sale.dart';
import '../../models/sell_listing.dart';
import '../../models/stock_entry.dart';
import '../../models/tapper.dart';
import '../../models/transport_trip.dart';

typedef Json = Map<String, dynamic>;

// -----------------------------------------------------------------------------
// Small readers

String? _date(DateTime? d) => d?.toIso8601String();

DateTime readDate(Object? v, [DateTime? fallback]) =>
    (v is String ? DateTime.tryParse(v) : null) ??
    fallback ??
    DateTime.fromMillisecondsSinceEpoch(0);

DateTime? readDateOrNull(Object? v) =>
    v is String ? DateTime.tryParse(v) : null;

double readNum(Object? v, [double fallback = 0]) =>
    v is num ? v.toDouble() : fallback;

int readInt(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;

String readStr(Object? v, [String fallback = '']) => v is String ? v : fallback;

String? readStrOrNull(Object? v) => v is String ? v : null;

bool readBool(Object? v, [bool fallback = false]) => v is bool ? v : fallback;

List<Json> readList(Object? v) => v is List
    ? [
        for (final e in v)
          if (e is Map) Map<String, dynamic>.from(e),
      ]
    : const [];

List<String> readStrings(Object? v) => v is List
    ? [
        for (final e in v)
          if (e is String) e,
      ]
    : const [];

/// An enum by name, or [fallback] when the name is unknown.
T readEnum<T extends Enum>(List<T> values, Object? v, T fallback) {
  for (final e in values) {
    if (e.name == v) return e;
  }
  return fallback;
}

// -----------------------------------------------------------------------------
// Stock

Json stockToJson(StockEntry s) => {
  'id': s.stockId,
  'lot': s.lotNumber,
  'type': s.productType,
  'qty': s.quantity,
  'sold': s.soldQuantity,
  'produced': _date(s.productionDate),
  'recorded': _date(s.dateRecorded),
  'source': s.source.name,
  'remarks': s.remarks,
  'adjustments': [
    for (final a in s.adjustments)
      {'amount': a.amount, 'reason': a.reason, 'date': _date(a.date)},
  ],
};

StockEntry stockFromJson(Json j) => StockEntry(
  stockId: readStr(j['id']),
  lotNumber: readStr(j['lot']),
  productType: readStr(j['type']),
  quantity: readNum(j['qty']),
  soldQuantity: readNum(j['sold']),
  productionDate: readDate(j['produced']),
  dateRecorded: readDate(j['recorded']),
  source: readEnum(StockSource.values, j['source'], StockSource.ownPlantation),
  remarks: readStrOrNull(j['remarks']),
  adjustments: [
    for (final a in readList(j['adjustments']))
      StockAdjustment(
        amount: readNum(a['amount']),
        reason: readStr(a['reason']),
        date: readDate(a['date']),
      ),
  ],
);

// -----------------------------------------------------------------------------
// Listings

Json termsToJson(ListingTerms t) => {
  'from': _date(t.availableFrom),
  'until': _date(t.availableUntil),
  'delivery': t.delivery.name,
  'location': t.location,
  'payment': t.paymentTiming.name,
  'methods': t.paymentMethods.toList(),
  'visibility': t.visibility.name,
  'contacts': t.contactMethods.toList(),
  'showPhone': t.showPhone,
  'notes': t.notes,
};

ListingTerms termsFromJson(Json j) => ListingTerms(
  availableFrom: readDate(j['from']),
  availableUntil: readDate(j['until']),
  delivery: readEnum(
    DeliveryOption.values,
    j['delivery'],
    DeliveryOption.buyerPicksUp,
  ),
  location: readStrOrNull(j['location']),
  paymentTiming: readEnum(
    PaymentTiming.values,
    j['payment'],
    PaymentTiming.onPickup,
  ),
  paymentMethods: readStrings(j['methods']).toSet(),
  visibility: readEnum(
    ListingVisibility.values,
    j['visibility'],
    ListingVisibility.allBuyers,
  ),
  contactMethods: readStrings(j['contacts']).toSet(),
  showPhone: readBool(j['showPhone'], true),
  notes: readStrOrNull(j['notes']),
);

Json listingToJson(SellListing l) => {
  'id': l.listingId,
  'number': l.listingNumber,
  'source': l.source.name,
  'stockId': l.stockId,
  'type': l.productType,
  'allocations': [
    for (final a in l.allocations) {'stockId': a.stockId, 'qty': a.quantity},
  ],
  'qty': l.listedQuantity,
  'price': l.askingPrice,
  'listedAt': _date(l.listedAt),
  'status': l.status.name,
  'completedAt': _date(l.completedAt),
  'cancelledAt': _date(l.cancelledAt),
  'terms': l.terms == null ? null : termsToJson(l.terms!),
};

SellListing listingFromJson(Json j) => SellListing(
  listingId: readStr(j['id']),
  listingNumber: readStr(j['number']),
  source: readEnum(ListingSource.values, j['source'], ListingSource.myStock),
  stockId: readStrOrNull(j['stockId']),
  productType: readStr(j['type']),
  allocations: [
    for (final a in readList(j['allocations']))
      StockAllocation(
        stockId: readStr(a['stockId']),
        quantity: readNum(a['qty']),
      ),
  ],
  listedQuantity: readNum(j['qty']),
  askingPrice: readNum(j['price']),
  listedAt: readDate(j['listedAt']),
  status: readEnum(ListingStatus.values, j['status'], ListingStatus.active),
  completedAt: readDateOrNull(j['completedAt']),
  cancelledAt: readDateOrNull(j['cancelledAt']),
  terms: j['terms'] is Map
      ? termsFromJson(Map<String, dynamic>.from(j['terms'] as Map))
      : null,
);

// -----------------------------------------------------------------------------
// Money in and out

Json paymentToJson(SalePayment p) => {
  'date': _date(p.date),
  'amount': p.amount,
  'method': p.method,
};

SalePayment paymentFromJson(Json j) => SalePayment(
  date: readDate(j['date']),
  amount: readNum(j['amount']),
  method: readStr(j['method'], 'Cash'),
);

Json saleToJson(Sale s) => {
  'id': s.id,
  'number': s.saleNumber,
  'date': _date(s.date),
  'buyer': s.buyer,
  'listingId': s.listingId,
  'listingNumber': s.listingNumber,
  'type': s.productType,
  'kg': s.kg,
  'rate': s.rate,
  'deductions': [
    for (final d in s.deductions)
      {'kind': d.kind.name, 'reason': d.reason, 'amount': d.amount},
  ],
  'due': _date(s.dueDate),
  'payments': [for (final p in s.payments) paymentToJson(p)],
};

/// Sales saved before deductions were a list had one rupee `cut`.
List<SaleDeduction> _deductionsFrom(Json j) {
  final list = [
    for (final d in readList(j['deductions']))
      SaleDeduction(
        kind: readEnum(DeductionKind.values, d['kind'], DeductionKind.money),
        reason: readStr(d['reason'], 'Deduction'),
        amount: readNum(d['amount']),
      ),
  ];
  final oldCut = readNum(j['cut']);
  if (list.isEmpty && oldCut > 0) {
    list.add(
      SaleDeduction(
        kind: DeductionKind.money,
        reason: readStr(j['cutReason'], 'Deduction'),
        amount: oldCut,
      ),
    );
  }
  return list;
}

Sale saleFromJson(Json j) {
  final date = readDate(j['date']);
  return Sale(
    id: readStr(j['id']),
    saleNumber: readStr(j['number']),
    date: date,
    buyer: readStr(j['buyer']),
    listingId: readStrOrNull(j['listingId']),
    listingNumber: readStrOrNull(j['listingNumber']),
    productType: readStr(j['type']),
    kg: readNum(j['kg']),
    rate: readNum(j['rate']),
    deductions: _deductionsFrom(j),
    dueDate: readDate(j['due'], date),
    payments: [for (final p in readList(j['payments'])) paymentFromJson(p)],
  );
}

Json purchaseToJson(Purchase p) => {
  'id': p.id,
  'number': p.purchaseNumber,
  'date': _date(p.date),
  'seller': p.seller,
  'type': p.productType,
  'kg': p.kg,
  'rate': p.rate,
  'deductions': [
    for (final d in p.deductions)
      {'kind': d.kind.name, 'reason': d.reason, 'amount': d.amount},
  ],
  'due': _date(p.dueDate),
  'payments': [for (final x in p.payments) paymentToJson(x)],
  'stockId': p.stockId,
  'lot': p.lotNumber,
};

Purchase purchaseFromJson(Json j) {
  final date = readDate(j['date']);
  return Purchase(
    id: readStr(j['id']),
    purchaseNumber: readStr(j['number']),
    date: date,
    seller: readStr(j['seller']),
    productType: readStr(j['type']),
    kg: readNum(j['kg']),
    rate: readNum(j['rate']),
    deductions: _deductionsFrom(j),
    dueDate: readDate(j['due'], date),
    payments: [for (final x in readList(j['payments'])) paymentFromJson(x)],
    stockId: readStrOrNull(j['stockId']),
    lotNumber: readStrOrNull(j['lot']),
  );
}

// -----------------------------------------------------------------------------
// Tappers

Json tapperToJson(Tapper t) => {
  'id': t.id,
  'reg': t.regNo,
  'name': t.name,
  'phone': t.phone,
  'added': _date(t.addedOn),
  'guardian': t.guardian,
  'birth': _date(t.birthDate),
  'village': t.village,
  'address': t.address,
  'idType': t.idType,
  'idNumber': t.idNumber,
  'emergency': t.emergency,
  'block': t.block,
  'trees': t.trees,
  'idProof': t.idProofPath,
  'leftOn': _date(t.leftOn),
  'leftReason': t.leftReason,
};

Tapper tapperFromJson(Json j) => Tapper(
  id: readStr(j['id']),
  regNo: readStr(j['reg']),
  name: readStr(j['name']),
  phone: readStrOrNull(j['phone']),
  addedOn: readDate(j['added']),
  guardian: readStrOrNull(j['guardian']),
  birthDate: readDateOrNull(j['birth']),
  village: readStrOrNull(j['village']),
  address: readStrOrNull(j['address']),
  idType: readStrOrNull(j['idType']),
  idNumber: readStrOrNull(j['idNumber']),
  emergency: readStrOrNull(j['emergency']),
  block: readStrOrNull(j['block']),
  trees: j['trees'] is num ? (j['trees'] as num).toInt() : null,
  idProofPath: readStrOrNull(j['idProof']),
  leftOn: readDateOrNull(j['leftOn']),
  leftReason: readStrOrNull(j['leftReason']),
);

Json tapperEntryToJson(TapperEntry e) => {
  'id': e.id,
  'tapperId': e.tapperId,
  'kind': e.kind.name,
  'amount': e.amount,
  'date': _date(e.date),
  'days': e.days,
  'method': e.method,
  'note': e.note,
};

TapperEntry tapperEntryFromJson(Json j) => TapperEntry(
  id: readStr(j['id']),
  tapperId: readStr(j['tapperId']),
  kind: readEnum(TapperEntryKind.values, j['kind'], TapperEntryKind.wages),
  amount: readNum(j['amount']),
  date: readDate(j['date']),
  days: j['days'] is num ? (j['days'] as num).toInt() : null,
  method: readStrOrNull(j['method']),
  note: readStrOrNull(j['note']),
);

// -----------------------------------------------------------------------------
// Farm expenses

Json expenseToJson(Expense e) => {
  'id': e.id,
  'name': e.name,
  'amount': e.amount,
  'method': e.method,
  'date': _date(e.date),
};

Expense expenseFromJson(Json j) => Expense(
  id: readStr(j['id']),
  name: readStr(j['name'], 'Expense'),
  amount: readNum(j['amount']),
  method: readStrOrNull(j['method']),
  date: readDate(j['date']),
);

// -----------------------------------------------------------------------------
// Express

Json placeToJson(TransportPlace p) => {
  'name': p.name,
  'kind': p.kind,
  'km': p.km,
};

TransportPlace placeFromJson(Json j) => TransportPlace(
  name: readStr(j['name']),
  kind: readStr(j['kind'], 'Place'),
  km: readNum(j['km'], 10),
);

Json tripToJson(TransportTrip t) => {
  'id': t.id,
  'number': t.tripNumber,
  'bookedAt': _date(t.bookedAt),
  'from': t.from,
  'to': t.to,
  'km': t.km,
  'kind': t.kind.name,
  'what': t.what,
  'kg': t.kg,
  'approxKg': t.approxKg,
  'vehicle': t.vehicleKey,
  'fare': t.fare,
  'payer': t.payer.name,
  'when': t.when,
  'step': t.step.name,
  'driver': t.driver,
  'deliveredAt': _date(t.deliveredAt),
  'saleId': t.saleId,
  'purchaseId': t.purchaseId,
  'orderRef': t.orderRef,
};

TransportTrip tripFromJson(Json j) => TransportTrip(
  id: readStr(j['id']),
  tripNumber: readStr(j['number']),
  bookedAt: readDate(j['bookedAt']),
  from: readStr(j['from']),
  to: readStr(j['to']),
  km: readNum(j['km']),
  kind: readEnum(MoveKind.values, j['kind'], MoveKind.other),
  what: readStr(j['what']),
  kg: readNum(j['kg']),
  approxKg: readBool(j['approxKg']),
  vehicleKey: readStr(j['vehicle'], 'erick'),
  fare: readNum(j['fare']),
  payer: readEnum(FarePayer.values, j['payer'], FarePayer.me),
  when: readStr(j['when'], 'Now'),
  step: readEnum(TripStep.values, j['step'], TripStep.finding),
  driver: readStr(j['driver']),
  deliveredAt: readDateOrNull(j['deliveredAt']),
  saleId: readStrOrNull(j['saleId']),
  purchaseId: readStrOrNull(j['purchaseId']),
  orderRef: readStrOrNull(j['orderRef']),
);

Json sharedToJson(SharedTrip s) => {
  'id': s.id,
  'to': s.to,
  'time': s.time,
  'going': s.going,
  'fare': s.fare,
  'joined': s.joined,
};

SharedTrip sharedFromJson(Json j) => SharedTrip(
  id: readStr(j['id']),
  to: readStr(j['to']),
  time: readStr(j['time']),
  going: readInt(j['going']),
  fare: readNum(j['fare']),
  joined: readBool(j['joined']),
);
