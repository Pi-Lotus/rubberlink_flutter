import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../core/formatters.dart';
import 'account_service.dart';
import 'online_listings.dart';

/// Where an online deal stands. The seller (grower) confirms last.
enum OnlineDealStatus {
  /// The buyer's price is on the table; the seller answers.
  offered,

  /// The seller's price is on the table; the buyer answers.
  countered,

  /// The buyer took the seller's price; the seller confirms.
  agreed,

  /// Deal made: names and numbers are shared.
  confirmed,

  cancelled,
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

  const OnlineDeal({
    required this.id,
    required this.listingId,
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
  });

  /// Short number to talk about it: RL-3F9A2C.
  String get number =>
      'RL-${(id.length > 6 ? id.substring(0, 6) : id).toUpperCase()}';

  bool get isMade => status == OnlineDealStatus.confirmed;
  bool get isOpen => status != OnlineDealStatus.cancelled;
  double get total => price * kg;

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
    );
  }
}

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

  /// My open offer on a listing, if I already made one.
  OnlineDeal? myOpenDealOn(String listingId) {
    for (final d in deals) {
      if (d.listingId == listingId && !amSeller(d) && d.isOpen) return d;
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
      _ => null,
    };
  }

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
        'Deal made · pickup ${formatShortDate(d.pickup)}',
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
    if (!d.isOpen) throw StateError('It’s cancelled already.');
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
    _authSub?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}
