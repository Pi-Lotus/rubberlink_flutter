import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../core/formatters.dart';
import '../core/storage/app_storage.dart';
import '../models/sell_listing.dart';
import 'account_service.dart';
import 'grower_inventory_service.dart';
import 'market_service.dart';
import 'online_listings.dart';
import 'online_wanted.dart';
import 'purchase_service.dart';
import 'sales_service.dart';

/// Where an online deal stands. The seller (grower) confirms last.
enum OnlineDealStatus {
  /// The buyer's price is on the table; the seller answers.
  offered,

  /// The seller's price is on the table; the buyer answers.
  countered,

  /// The buyer took the seller's price; the seller confirms.
  agreed,

  /// Deal made: names and numbers are shared; waiting for pickup.
  confirmed,

  /// The buyer weighed at pickup; the seller checks the weight.
  weighing,

  /// Picked up and in both Khatas; waiting for payment.
  pickedUp,

  /// The buyer says they paid; the seller checks.
  paidMarked,

  /// Paid and done (then each side rates the other).
  paid,

  cancelled,
}

/// Stars (1–5) and tags one side gave the other.
class OnlineRating {
  final int stars;
  final List<String> tags;

  const OnlineRating(this.stars, this.tags);

  static OnlineRating? fromMap(Object? v) {
    if (v is! Map || v['stars'] is! int) return null;
    return OnlineRating(
      v['stars'] as int,
      ((v['tags'] as List?) ?? const []).whereType<String>().toList(),
    );
  }
}

/// A line in the deal: an offer card when [price] is set.
class OnlineDealMessage {
  final bool bySeller;
  final String text;
  final double? price;
  final DateTime at;

  const OnlineDealMessage({
    required this.bySeller,
    required this.text,
    this.price,
    required this.at,
  });

  bool get isOffer => price != null;
}

DateTime? _date(Object? v) => switch (v) {
  Timestamp t => t.toDate(),
  DateTime d => d,
  _ => null,
};

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// One buyer's offer on one listing, from offer to deal made.
class OnlineDeal {
  final String id;
  final String listingId;

  /// The wanted post this answers, when the seller offered on one.
  final String? wantedId;
  final String sellerUid;
  final String buyerUid;
  final String sellerRole;
  final String productType;
  final double askPrice;
  final String payment;

  /// State, district, block, village.
  final List<String> sellerPlace;
  final List<String> buyerPlace;
  final double kg;
  final double price;
  final DateTime pickup;
  final OnlineDealStatus status;
  final List<OnlineDealMessage> messages;

  /// Shared once the deal is made.
  final String? sellerName;
  final String? sellerPhone;
  final String? buyerName;
  final String? buyerPhone;

  final String? cancelledBy;
  final String? cancelReason;
  final DateTime createdAt;

  /// At pickup: the weight and, when less than agreed, why.
  final double? weighedKg;
  final String? weighReason;

  /// What the buyer says they paid.
  final double? paidAmount;
  final String? paidMethod;
  final String? paidRef;

  final OnlineRating? ratingBySeller;
  final OnlineRating? ratingByBuyer;

  const OnlineDeal({
    required this.id,
    required this.listingId,
    this.wantedId,
    required this.sellerUid,
    required this.buyerUid,
    this.sellerRole = 'grower',
    required this.productType,
    required this.askPrice,
    this.payment = '',
    required this.sellerPlace,
    required this.buyerPlace,
    required this.kg,
    required this.price,
    required this.pickup,
    required this.status,
    this.messages = const [],
    this.sellerName,
    this.sellerPhone,
    this.buyerName,
    this.buyerPhone,
    this.cancelledBy,
    this.cancelReason,
    required this.createdAt,
    this.weighedKg,
    this.weighReason,
    this.paidAmount,
    this.paidMethod,
    this.paidRef,
    this.ratingBySeller,
    this.ratingByBuyer,
  });

  /// Short number to talk about it: RL-3F9A2C.
  String get number =>
      'RL-${(id.length > 6 ? id.substring(0, 6) : id).toUpperCase()}';

  /// Made: confirmed or later, and not cancelled.
  bool get isMade =>
      status.index >= OnlineDealStatus.confirmed.index &&
      status != OnlineDealStatus.cancelled;

  /// Still going: not cancelled and not paid.
  bool get isOpen =>
      status != OnlineDealStatus.cancelled && status != OnlineDealStatus.paid;

  /// Can be cancelled: anything before pickup.
  bool get canCancel => status.index <= OnlineDealStatus.confirmed.index;

  /// Picked up: in both Khatas.
  bool get isPickedUp =>
      status.index >= OnlineDealStatus.pickedUp.index &&
      status != OnlineDealStatus.cancelled;

  /// The kg that goes in Khata: the weighed kg, else the deal kg.
  double get finalKg => weighedKg ?? kg;
  double get total => price * finalKg;

  /// Reads a saved deal; null when something needed is missing.
  static OnlineDeal? fromMap(String id, Map<String, dynamic> j) {
    List<String> place(Object? v) =>
        (v as List?)?.whereType<String>().toList() ?? const [];
    final sp = place(j['sellerPlace']);
    final bp = place(j['buyerPlace']);
    final kg = j['kg'];
    final price = j['price'];
    final ask = j['askPrice'];
    final pickup = _date(j['pickup']);
    final status = OnlineDealStatus.values
        .where((s) => s.name == j['status'])
        .firstOrNull;
    if (sp.length != 4 ||
        bp.length != 4 ||
        kg is! num ||
        price is! num ||
        ask is! num ||
        pickup == null ||
        status == null) {
      return null;
    }
    final messages = <OnlineDealMessage>[];
    for (final m in (j['messages'] as List?) ?? const []) {
      if (m is! Map) continue;
      final p = m['price'];
      messages.add(
        OnlineDealMessage(
          bySeller: m['by'] == 'seller',
          text: (m['text'] as String?) ?? '',
          price: p is num ? p.toDouble() : null,
          at: _date(m['at']) ?? DateTime(2000),
        ),
      );
    }
    messages.sort((a, b) => a.at.compareTo(b.at));
    return OnlineDeal(
      id: id,
      listingId: (j['listingId'] as String?) ?? '',
      wantedId: j['wantedId'] as String?,
      sellerUid: (j['sellerUid'] as String?) ?? '',
      buyerUid: (j['buyerUid'] as String?) ?? '',
      sellerRole: j['sellerRole'] == 'dealer' ? 'dealer' : 'grower',
      productType: (j['productType'] as String?) ?? '',
      askPrice: ask.toDouble(),
      payment: (j['payment'] as String?) ?? '',
      sellerPlace: sp,
      buyerPlace: bp,
      kg: kg.toDouble(),
      price: price.toDouble(),
      pickup: pickup,
      status: status,
      messages: messages,
      sellerName: j['sellerName'] as String?,
      sellerPhone: j['sellerPhone'] as String?,
      buyerName: j['buyerName'] as String?,
      buyerPhone: j['buyerPhone'] as String?,
      cancelledBy: j['cancelledBy'] as String?,
      cancelReason: j['cancelReason'] as String?,
      createdAt: _date(j['createdAt']) ?? DateTime.now(),
      weighedKg: _double(j['weighedKg']),
      weighReason: j['weighReason'] as String?,
      paidAmount: _double(j['paidAmount']),
      paidMethod: j['paidMethod'] as String?,
      paidRef: j['paidRef'] as String?,
      ratingBySeller: OnlineRating.fromMap(j['ratingBySeller']),
      ratingByBuyer: OnlineRating.fromMap(j['ratingByBuyer']),
    );
  }
}

double? _double(Object? v) => v is num ? v.toDouble() : null;

/// Deals with real people on RubberLink. Growers sell; dealers buy (and
/// sell too). The rules are the demo's: the seller confirms last, a buyer
/// may take part of a listing, and names show only once the deal is made.
abstract class OnlineDeals extends ChangeNotifier {
  static OnlineDeals current = NoOnlineDeals();

  /// False on the demo (tests, desktop): nothing goes online.
  bool get isOnline;

  /// My sign-in id, or null when signed out.
  String? get myUid;

  /// My deals, either side.
  List<OnlineDeal> get deals;

  /// Saves a new deal; returns its id.
  @protected
  Future<String> create(Map<String, dynamic> data);

  /// Changes a deal, adding [message] (if any) to its lines.
  @protected
  Future<void> change(
    String id,
    Map<String, dynamic> changes, {
    Map<String, dynamic>? message,
  });

  // ---------------------------------------------------------------------------
  // Reading

  OnlineDeal? byId(String id) {
    for (final d in deals) {
      if (d.id == id) return d;
    }
    return null;
  }

  bool amSeller(OnlineDeal d) => d.sellerUid == myUid;

  /// Deals where I sell (or buy), the ones waiting on me first, then newest.
  List<OnlineDeal> selling() => _sorted(deals.where(amSeller));
  List<OnlineDeal> buying() => _sorted(deals.where((d) => !amSeller(d)));

  List<OnlineDeal> _sorted(Iterable<OnlineDeal> all) =>
      all.toList()..sort((a, b) {
        final ta = myTurn(a) != null ? 0 : 1;
        final tb = myTurn(b) != null ? 0 : 1;
        if (ta != tb) return ta - tb;
        final oa = a.isOpen ? 0 : 1;
        final ob = b.isOpen ? 0 : 1;
        return oa != ob ? oa - ob : b.createdAt.compareTo(a.createdAt);
      });

  /// Something waits on me.
  bool get needsMe => deals.any((d) => myTurn(d) != null);

  /// My offer on a listing that's still before pickup, if any (one at a
  /// time; after pickup I can offer for more of what's left).
  OnlineDeal? myOpenDealOn(String listingId) {
    for (final d in deals) {
      if (d.listingId == listingId &&
          !amSeller(d) &&
          d.canCancel &&
          d.status != OnlineDealStatus.cancelled) {
        return d;
      }
    }
    return null;
  }

  /// What waits on me, or null when it's the other side's turn.
  String? myTurn(OnlineDeal d) {
    final s = amSeller(d);
    return switch (d.status) {
      OnlineDealStatus.offered => s ? 'Answer the offer' : null,
      OnlineDealStatus.countered => s ? null : 'Answer the counter',
      OnlineDealStatus.agreed => s ? 'Confirm the deal' : null,
      OnlineDealStatus.confirmed => s ? null : 'Weigh at pickup',
      OnlineDealStatus.weighing => s ? 'Check the weight' : null,
      OnlineDealStatus.pickedUp => s ? null : 'Pay the seller',
      OnlineDealStatus.paidMarked => s ? 'Check the payment' : null,
      OnlineDealStatus.paid =>
        (s ? d.ratingBySeller : d.ratingByBuyer) == null
            ? 'Rate the deal'
            : null,
      OnlineDealStatus.cancelled => null,
    };
  }

  /// The buyer didn't come by the pickup day.
  bool isNoShow(OnlineDeal d, [DateTime? now]) =>
      d.status == OnlineDealStatus.confirmed &&
      _day(now ?? DateTime.now()).isAfter(_day(d.pickup));

  /// One line on where it stands.
  String statusLine(OnlineDeal d) {
    final s = amSeller(d);
    final p = formatRupees(d.price);
    return switch (d.status) {
      OnlineDealStatus.offered => s ? 'New offer · $p/kg' : 'Waiting for them',
      OnlineDealStatus.countered =>
        s ? 'Waiting for the buyer' : 'They ask $p/kg',
      OnlineDealStatus.agreed =>
        s ? 'Buyer agreed · confirm it' : 'Waiting for them to confirm',
      OnlineDealStatus.confirmed =>
        'Deal made · pickup ${formatShortDate(d.pickup)}'
            '${isNoShow(d) ? ' · ${s ? 'buyer didn’t come' : 'late'}' : ''}',
      OnlineDealStatus.weighing =>
        s
            ? 'Buyer weighed ${formatKg(d.finalKg)}'
            : 'Waiting for them to check the weight',
      OnlineDealStatus.pickedUp =>
        s ? 'Picked up · waiting for payment' : 'Picked up · to pay',
      OnlineDealStatus.paidMarked =>
        s ? 'Buyer says paid' : 'Waiting for them to confirm payment',
      OnlineDealStatus.paid => myTurn(d) == null ? 'Done' : 'Paid · rate it',
      OnlineDealStatus.cancelled =>
        d.cancelledBy == myUid ? 'You cancelled' : 'They cancelled',
    };
  }

  /// The other side's name: hidden until the deal is made.
  String otherName(OnlineDeal d) {
    final s = amSeller(d);
    final name = s ? d.buyerName : d.sellerName;
    if (d.isMade && name != null && name.isNotEmpty) return name;
    final place = s ? d.buyerPlace : d.sellerPlace;
    final who = s ? 'Dealer' : (d.sellerRole == 'dealer' ? 'Dealer' : 'Grower');
    return '$who in ${place[3]}';
  }

  /// The other side's number, once the deal is made.
  String? otherPhone(OnlineDeal d) {
    if (!d.isMade) return null;
    return amSeller(d) ? d.buyerPhone : d.sellerPhone;
  }

  // ---------------------------------------------------------------------------
  // Moves

  Account _me() {
    final a = AccountService.instance.account;
    if (a == null || !AccountService.instance.signedIn || myUid == null) {
      throw StateError('Sign in first.');
    }
    return a;
  }

  OnlineDeal _need(String id) {
    final d = byId(id);
    if (d == null) throw StateError('Deal not found.');
    return d;
  }

  Map<String, dynamic> _line(bool bySeller, String text, {double? price}) => {
    'by': bySeller ? 'seller' : 'buyer',
    'text': text,
    'price': ?price,
    'at': DateTime.now(),
  };

  /// A dealer offers on [l]: part of it is fine.
  Future<String> makeOffer(
    OnlineListing l, {
    required double price,
    required double kg,
    required DateTime pickup,
  }) async {
    final me = _me();
    if (me.isGrower) throw StateError('Growers sell; only dealers buy.');
    if (l.ownerUid.isEmpty || l.ownerUid == myUid) {
      throw StateError('You can’t buy your own listing.');
    }
    if (myOpenDealOn(l.id) != null) {
      throw StateError('You already have an offer on this listing.');
    }
    if (price <= 0) throw StateError('Enter your price.');
    if (price > 10000) throw StateError('That price looks wrong.');
    if (kg <= 0) throw StateError('Enter how much you want.');
    if (kg > l.kg + 0.001) {
      throw StateError('Only ${formatKg(l.kg)} is for sale.');
    }
    final day = _day(pickup);
    if (day.isBefore(_day(DateTime.now()))) {
      throw StateError('Pick a pickup day from today on.');
    }
    return create({
      'listingId': l.id,
      'sellerUid': l.ownerUid,
      'buyerUid': myUid,
      'parties': [l.ownerUid, myUid],
      'sellerRole': l.sellerRole,
      'buyerRole': 'dealer',
      'productType': l.productType,
      'askPrice': l.price,
      'payment': l.payment,
      'sellerPlace': l.place,
      'buyerPlace': me.place,
      'kg': kg,
      'price': price,
      'pickup': day,
      'status': OnlineDealStatus.offered.name,
      'messages': [
        _line(
          false,
          'Offer for ${formatKg(kg)}, pickup ${formatShortDate(day)}.',
          price: price,
        ),
      ],
    });
  }

  /// A new price: the seller asks for more, or the buyer offers less than
  /// the seller's counter.
  Future<void> counter(String id, double price) async {
    _me();
    final d = _need(id);
    final s = amSeller(d);
    final p = formatRupees(d.price);
    if (s && d.status == OnlineDealStatus.offered) {
      if (price <= d.price) {
        throw StateError('Ask for more than their $p, or accept it.');
      }
    } else if (!s && d.status == OnlineDealStatus.countered) {
      if (price >= d.price) {
        throw StateError('Offer less than their $p, or accept it.');
      }
      if (price <= 0) throw StateError('Enter your price.');
    } else {
      throw StateError('It’s not your turn.');
    }
    if (price > 10000) throw StateError('That price looks wrong.');
    await change(id, {
      'status': s
          ? OnlineDealStatus.countered.name
          : OnlineDealStatus.offered.name,
      'price': price,
    }, message: _line(s, 'Can you do ${formatRupees(price)}?', price: price));
  }

  /// Yes to the price on the table. The seller's yes makes the deal (and
  /// shares their name and number); the buyer's yes waits for the seller.
  Future<void> accept(String id) async {
    final me = _me();
    final d = _need(id);
    final s = amSeller(d);
    final p = formatRupees(d.price);
    if (s &&
        (d.status == OnlineDealStatus.offered ||
            d.status == OnlineDealStatus.agreed)) {
      await change(
        id,
        {
          'status': OnlineDealStatus.confirmed.name,
          'sellerName': me.name,
          'sellerPhone': '+91${me.phone}',
        },
        message: _line(
          true,
          'Deal made: ${formatKg(d.kg)} at $p/kg. '
          'Pickup ${formatShortDate(d.pickup)}.',
        ),
      );
    } else if (!s && d.status == OnlineDealStatus.countered) {
      await change(id, {
        'status': OnlineDealStatus.agreed.name,
      }, message: _line(false, 'OK, $p done.'));
    } else {
      throw StateError('It’s not your turn.');
    }
  }

  /// Either side, before pickup.
  Future<void> cancel(String id, String reason) async {
    _me();
    final d = _need(id);
    if (d.status == OnlineDealStatus.cancelled) {
      throw StateError('It’s cancelled already.');
    }
    if (!d.canCancel) {
      throw StateError('It’s picked up already, so it can’t be cancelled.');
    }
    final r = reason.trim();
    if (r.isEmpty) throw StateError('Pick a reason.');
    await change(id, {
      'status': OnlineDealStatus.cancelled.name,
      'cancelledBy': myUid,
      'cancelReason': r.length > 120 ? r.substring(0, 120) : r,
    }, message: _line(amSeller(d), 'Cancelled: $r.'));
  }

  /// Once the deal is made, the buyer shares their name and number too.
  @protected
  Future<void> shareMyName(OnlineDeal d) async {
    final a = AccountService.instance.account;
    if (a == null || amSeller(d) || !d.isMade || d.buyerName != null) return;
    await change(d.id, {'buyerName': a.name, 'buyerPhone': '+91${a.phone}'});
  }

  // ---------------------------------------------------------------------------
  // Pickup, payment, rating

  void _turn(OnlineDeal d, OnlineDealStatus s, {required bool seller}) {
    if (d.status != s || amSeller(d) != seller) {
      throw StateError('It’s not your turn.');
    }
  }

  /// My offer still running on a wanted post, if any.
  OnlineDeal? myOfferOnWanted(String wantedId) {
    for (final d in deals) {
      if (d.wantedId == wantedId &&
          amSeller(d) &&
          d.canCancel &&
          d.status != OnlineDealStatus.cancelled) {
        return d;
      }
    }
    return null;
  }

  /// Offers (deals) on one of my wanted posts, newest first.
  List<OnlineDeal> offersOnWanted(String wantedId) =>
      deals.where((d) => d.wantedId == wantedId && !amSeller(d)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  /// A seller answers a wanted post from My Stock: the kg is held in a
  /// listing just for this buyer, and my price goes to them as a counter
  /// (they accept or offer less; I confirm last).
  Future<String> offerToWanted(
    OnlineWantedPost w, {
    required double kg,
    required double price,
    required DateTime pickup,
  }) async {
    final me = _me();
    if (w.ownerUid == myUid) throw StateError('That’s your own post.');
    if (!w.open || !w.until.isAfter(DateTime.now())) {
      throw StateError('This post has closed.');
    }
    if (myOfferOnWanted(w.id) != null) {
      throw StateError('You already offered on this post.');
    }
    if (kg <= 0) throw StateError('Enter how much you offer.');
    if (kg > w.kg + 0.001) {
      throw StateError('They want only ${formatKg(w.kg)}.');
    }
    if (price <= 0) throw StateError('Enter your price.');
    if (price > 10000) throw StateError('That price looks wrong.');
    final day = _day(pickup);
    if (day.isBefore(_day(DateTime.now()))) {
      throw StateError('Pick a pickup day from today on.');
    }
    final have = MarketService.instance.availableKg(w.productType);
    if (kg > have + 0.001) {
      throw StateError(
        'You have ${formatKg(have)} of ${w.productType} free in My Stock.',
      );
    }
    final inv = GrowerInventoryService.instance;
    final localId = inv.generateListingId();
    final now = DateTime.now();
    const timing = PaymentTiming.onPickup;
    inv.addListing(
      SellListing(
        listingId: localId,
        productType: w.productType,
        listedQuantity: kg,
        askingPrice: price,
        listedAt: now,
        terms: ListingTerms.standard(now).copyWith(
          paymentTiming: timing,
          visibility: ListingVisibility.chosenBuyers,
        ),
      ),
    );
    try {
      return await create({
        'listingId':
            '${myUid}_${localId.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '-')}',
        'wantedId': w.id,
        'sellerUid': myUid,
        'buyerUid': w.ownerUid,
        'parties': [myUid, w.ownerUid],
        'sellerRole': me.role.name,
        'buyerRole': 'dealer',
        'productType': w.productType,
        'askPrice': price,
        'payment': timing.label,
        'sellerPlace': me.place,
        'buyerPlace': w.place,
        'kg': kg,
        'price': price,
        'pickup': day,
        'status': OnlineDealStatus.countered.name,
        'messages': [
          _line(
            true,
            'For your post: ${formatKg(kg)} ${w.productType}, pickup '
            '${formatShortDate(day)}.',
            price: price,
          ),
        ],
      });
    } catch (_) {
      inv.cancelListing(localId); // not sent: free the stock again
      rethrow;
    }
  }

  /// The buyer didn't come: the seller gives one more day.
  Future<void> oneMoreDay(String id) async {
    _me();
    final d = _need(id);
    _turn(d, OnlineDealStatus.confirmed, seller: true);
    if (!isNoShow(d)) throw StateError('The pickup day hasn’t passed yet.');
    final day = _day(DateTime.now()).add(const Duration(days: 1));
    await change(id, {
      'pickup': day,
    }, message: _line(true, 'Please pick up by ${formatShortDate(day)}.'));
  }

  /// The buyer weighs at pickup. Less than agreed needs a reason; the
  /// seller then checks it.
  Future<void> weigh(String id, double kg, {String? reason}) async {
    _me();
    final d = _need(id);
    _turn(d, OnlineDealStatus.confirmed, seller: false);
    if (kg <= 0 || kg > d.kg + 0.001) {
      throw StateError('Enter up to the ${formatKg(d.kg)} agreed.');
    }
    final less = d.kg - kg > 0.001;
    final why = (reason ?? '').trim();
    if (less && why.isEmpty) throw StateError('Pick why the weight is less.');
    await change(
      id,
      {
        'status': OnlineDealStatus.weighing.name,
        'weighedKg': less ? kg : d.kg,
        'weighReason': less ? why : '',
      },
      message: _line(
        false,
        less
            ? 'Weighed ${formatKg(kg)} (${formatKg(d.kg - kg)} less · '
                  '${why.toLowerCase()}). New total '
                  '${formatRupees(kg * d.price)}.'
            : 'Weighed ${formatKg(d.kg)}, as agreed.',
      ),
    );
  }

  /// The seller agrees to the weight (or gives their own, up to the deal
  /// kg): picked up. It goes in both Khatas.
  Future<void> agreeWeight(String id, {double? ownKg}) async {
    _me();
    final d = _need(id);
    _turn(d, OnlineDealStatus.weighing, seller: true);
    final kg = ownKg ?? d.finalKg;
    if (kg <= 0 || kg > d.kg + 0.001) {
      throw StateError('Enter up to the ${formatKg(d.kg)} agreed.');
    }
    // Check My Listings can take the sale before telling the buyer.
    final l = _myListing(d);
    if (l == null || l.status != ListingStatus.active) {
      throw StateError(
        'This listing was closed in My Listings, so it can’t be sold here.',
      );
    }
    if (kg > l.listedQuantity + 0.001) {
      throw StateError('Only ${formatKg(l.listedQuantity)} is listed now.');
    }
    await change(
      id,
      {'status': OnlineDealStatus.pickedUp.name, 'weighedKg': kg},
      message: _line(
        true,
        ownKg == null
            ? 'Agreed ${formatKg(kg)}. Total ${formatRupees(kg * d.price)}.'
            : 'My scale says ${formatKg(kg)}. Total '
                  '${formatRupees(kg * d.price)}.',
      ),
    );
    syncBooks();
  }

  /// The buyer pays the whole amount and says how.
  Future<void> markPaid(String id, String method, {String? ref}) async {
    _me();
    final d = _need(id);
    _turn(d, OnlineDealStatus.pickedUp, seller: false);
    final r = (ref ?? '').trim();
    final amount = (d.total * 100).roundToDouble() / 100;
    await change(
      id,
      {
        'status': OnlineDealStatus.paidMarked.name,
        'paidAmount': amount,
        'paidMethod': method,
        'paidRef': r.length > 40 ? r.substring(0, 40) : r,
      },
      message: _line(
        false,
        'Paid ${formatRupees(amount)} by $method'
        '${r.isEmpty ? '' : ' · ref $r'}.',
      ),
    );
  }

  /// The seller got the money: paid, and it goes in both cashbooks.
  Future<void> gotPayment(String id) async {
    _me();
    final d = _need(id);
    _turn(d, OnlineDealStatus.paidMarked, seller: true);
    await change(id, {
      'status': OnlineDealStatus.paid.name,
    }, message: _line(true, 'Got it, thank you.'));
    syncBooks();
  }

  /// The seller hasn't got it yet: back to waiting for payment.
  Future<void> notReceived(String id) async {
    _me();
    final d = _need(id);
    _turn(d, OnlineDealStatus.paidMarked, seller: true);
    await change(id, {
      'status': OnlineDealStatus.pickedUp.name,
    }, message: _line(true, 'The money hasn’t come yet. Please check.'));
  }

  /// Once paid: stars (1–5) and tags for the other side, once.
  Future<void> rate(String id, int stars, List<String> tags) async {
    _me();
    final d = _need(id);
    if (d.status != OnlineDealStatus.paid) {
      throw StateError('Rate it once it’s paid.');
    }
    final s = amSeller(d);
    if ((s ? d.ratingBySeller : d.ratingByBuyer) != null) {
      throw StateError('You rated it already.');
    }
    if (stars < 1 || stars > 5) throw StateError('Pick 1 to 5 stars.');
    await change(id, {
      s ? 'ratingBySeller' : 'ratingByBuyer': {
        'stars': stars,
        'tags': tags.take(5).toList(),
      },
    });
  }

  // ---------------------------------------------------------------------------
  // Khata

  /// Why a picked-up deal isn't in this phone's books yet, by deal id.
  final Map<String, String> bookingProblems = {};

  /// True when the books loaded on this phone are the signed-in number's,
  /// so a deal is booked to the right person.
  @protected
  bool get booksAreMine {
    final a = AccountService.instance.account;
    if (a == null || !AccountService.instance.signedIn || myUid == null) {
      return false;
    }
    final owner = AppStorage.instance.owner;
    return owner == null || owner == a.phone;
  }

  /// False while a change of mine to the deal waits for the server.
  @protected
  bool isSettled(String id) => true;

  /// The local sale or purchase id for a deal already booked here.
  String? bookedAs(String dealId) =>
      MarketService.instance.onlineBooked[dealId];

  /// My listing a deal is on, following any listing made for what was left
  /// after a part sale.
  SellListing? _myListing(OnlineDeal d) {
    final prefix = '${d.sellerUid}_';
    if (!d.listingId.startsWith(prefix)) return null;
    var id = d.listingId.substring(prefix.length);
    final relisted = MarketService.instance.onlineRelisted;
    for (var i = 0; i < 20; i++) {
      final l = GrowerInventoryService.instance.listingById(id);
      if (l != null && l.status == ListingStatus.active) return l;
      final next = relisted[id];
      if (next == null) return l;
      id = next;
    }
    return null;
  }

  /// Puts picked-up deals in this phone's Khata (a sale for the seller, a
  /// purchase and My Stock for the buyer), and payments once paid. Each
  /// only once. A part sale leaves the rest listed.
  void syncBooks() {
    if (!booksAreMine) return;
    final market = MarketService.instance;
    var changed = false;
    for (final d in deals) {
      // My offer on a wanted post fell through: free the stock it held.
      if (d.status == OnlineDealStatus.cancelled &&
          d.wantedId != null &&
          amSeller(d) &&
          isSettled(d.id)) {
        final l = _myListing(d);
        if (l != null &&
            l.status == ListingStatus.active &&
            l.terms?.visibility == ListingVisibility.chosenBuyers) {
          GrowerInventoryService.instance.cancelListing(l.listingId);
          changed = true;
        }
        continue;
      }
      if (!d.isPickedUp || !isSettled(d.id)) continue;
      final seller = amSeller(d);
      final within7 = d.payment == PaymentTiming.within7Days.label;
      try {
        if (!market.onlineBooked.containsKey(d.id)) {
          if (seller) {
            final l = _myListing(d);
            if (l == null || l.status != ListingStatus.active) {
              throw StateError(
                'Not in Khata: the listing was closed in My Listings.',
              );
            }
            final listed = l.listedQuantity;
            final sale = SalesService.instance.recordListingSale(
              listingId: l.listingId,
              buyer: d.buyerName ?? otherName(d),
              kg: d.finalKg,
              rate: d.price,
              dueInDays: within7 ? 7 : 0,
            );
            market.onlineBooked[d.id] = sale.id;
            _relistRest(l, listed - d.kg);
          } else {
            final p = PurchaseService.instance.recordPurchase(
              seller: d.sellerName ?? otherName(d),
              productType: d.productType,
              kg: d.finalKg,
              rate: d.price,
              dueInDays: within7 ? 7 : 0,
              addToStock: true,
            );
            market.onlineBooked[d.id] = p.id;
          }
          changed = true;
        }
        final booked = market.onlineBooked[d.id]!;
        if (d.status == OnlineDealStatus.paid &&
            !market.onlinePaid.contains(d.id)) {
          final method = d.paidMethod ?? 'UPI';
          final amount = d.paidAmount ?? d.total;
          if (seller) {
            final due = SalesService.instance.sales
                .firstWhere((s) => s.id == booked)
                .due;
            if (due > 0.005) {
              SalesService.instance.addPayment(
                booked,
                amount: amount < due ? amount : due,
                method: method,
              );
            }
          } else {
            final owed = PurchaseService.instance.purchases
                .firstWhere((p) => p.id == booked)
                .owed;
            if (owed > 0.005) {
              PurchaseService.instance.pay(
                booked,
                amount: amount < owed ? amount : owed,
                method: method,
              );
            }
          }
          market.onlinePaid.add(d.id);
          changed = true;
        }
        changed = bookingProblems.remove(d.id) != null || changed;
      } on StateError catch (e) {
        if (bookingProblems[d.id] != e.message) {
          bookingProblems[d.id] = e.message;
          changed = true;
        }
      }
    }
    if (changed) notifyListeners();
  }

  /// After a part sale, what's left stays listed (and online).
  void _relistRest(SellListing sold, double rest) {
    if (rest < 0.5) return;
    final inv = GrowerInventoryService.instance;
    final id = inv.generateListingId();
    try {
      inv.addListing(
        SellListing(
          listingId: id,
          source: sold.source,
          stockId: sold.stockId,
          productType: sold.productType,
          listedQuantity: rest,
          askingPrice: sold.askingPrice,
          listedAt: sold.listedAt,
          terms: sold.terms,
        ),
      );
      MarketService.instance.onlineRelisted[sold.listingId] = id;
    } on StateError catch (e) {
      debugPrint('What was left wasn’t listed again: ${e.message}');
    }
  }
}

/// No server: no online deals. Moves fail with a plain message.
class NoOnlineDeals extends OnlineDeals {
  @override
  bool get isOnline => false;

  @override
  String? get myUid => null;

  @override
  List<OnlineDeal> get deals => const [];

  @override
  Future<String> create(Map<String, dynamic> data) =>
      throw StateError('Not online.');

  @override
  Future<void> change(
    String id,
    Map<String, dynamic> changes, {
    Map<String, dynamic>? message,
  }) => throw StateError('Not online.');
}

/// Firestore: deals/{id}, the ones I'm a side of, live.
class FirebaseOnlineDeals extends OnlineDeals {
  FirebaseOnlineDeals() {
    _authSub = _auth.authStateChanges().listen(_watch);
    // Another number's books loaded: book its picked-up deals (after the
    // books have switched).
    AccountService.instance.addListener(_accountChanged);
  }

  void _accountChanged() => scheduleMicrotask(syncBooks);

  /// The signed-in phone number is this account's too.
  @override
  bool get booksAreMine {
    final a = AccountService.instance.account;
    return super.booksAreMine &&
        a != null &&
        _auth.currentUser?.phoneNumber == '+91${a.phone}';
  }

  final _auth = FirebaseAuth.instance;
  CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance.collection('deals');

  StreamSubscription<User?>? _authSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  String? _uid;
  List<OnlineDeal> _deals = [];

  /// Deals I already shared my name on (so it's sent once).
  final Set<String> _shared = {};

  /// Deals with a change of mine the server hasn't taken yet.
  final Set<String> _pending = {};

  /// Only what the server took goes in Khata.
  @override
  bool isSettled(String id) => !_pending.contains(id);

  @override
  bool get isOnline => true;

  @override
  String? get myUid => _uid;

  @override
  List<OnlineDeal> get deals => _deals;

  void _watch(User? user) {
    _sub?.cancel();
    _sub = null;
    _uid = user?.uid;
    _deals = [];
    _shared.clear();
    notifyListeners();
    if (user == null) return;
    _sub = _col.where('parties', arrayContains: user.uid).snapshots().listen((
      snap,
    ) {
      _pending
        ..clear()
        ..addAll([
          for (final doc in snap.docs)
            if (doc.metadata.hasPendingWrites) doc.id,
        ]);
      _deals = [
        for (final doc in snap.docs) ?OnlineDeal.fromMap(doc.id, doc.data()),
      ];
      notifyListeners();
      for (final d in _deals) {
        if (!amSeller(d) && d.isMade && d.buyerName == null) {
          if (_shared.add(d.id)) {
            shareMyName(d)
                .catchError((Object e) => debugPrint('Name not shared: $e'));
          }
        }
      }
      syncBooks(); // picked up or paid: into this phone's Khata
    }, onError: (Object e) => debugPrint('Deals not loaded: $e'));
  }

  @override
  Future<String> create(Map<String, dynamic> data) async {
    final doc = _col.doc();
    await _send(
      doc.set({
        ...data,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
    return doc.id;
  }

  @override
  Future<void> change(
    String id,
    Map<String, dynamic> changes, {
    Map<String, dynamic>? message,
  }) => _send(
    _col.doc(id).update({
      ...changes,
      'messages': ?(message == null ? null : FieldValue.arrayUnion([message])),
      'updatedAt': FieldValue.serverTimestamp(),
    }),
  );

  /// Waits for the server; plain words when it says no or is slow.
  Future<void> _send(Future<void> write) async {
    try {
      await write.timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw StateError(
        'Slow internet. It will go through when you’re back online.',
      );
    } on FirebaseException catch (e) {
      debugPrint('Deal not saved: $e');
      throw StateError(switch (e.code) {
        'permission-denied' =>
          'That didn’t go through: the deal may have just changed. '
              'Look again.',
        'unavailable' => 'No internet. Check it and try again.',
        _ => 'Couldn’t save. Try again.',
      });
    }
  }

  @override
  void dispose() {
    AccountService.instance.removeListener(_accountChanged);
    _authSub?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}
