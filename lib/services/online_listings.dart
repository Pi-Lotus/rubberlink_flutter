import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../core/storage/app_storage.dart';
import '../models/sell_listing.dart';
import 'account_service.dart';
import 'grower_inventory_service.dart';

/// A listing someone else put in the market, as buyers see it. No name or
/// number: those show once a deal is made.
class OnlineListing {
  final String id;

  /// Who listed it (their sign-in id). Not a name.
  final String ownerUid;
  final String sellerRole; // grower or dealer
  final String listingNumber;
  final String productType;
  final double kg;
  final double price;

  /// State, district, block, village.
  final List<String> place;
  final DateTime until;
  final String delivery;
  final String payment;

  const OnlineListing({
    required this.id,
    this.ownerUid = '',
    required this.sellerRole,
    required this.listingNumber,
    required this.productType,
    required this.kg,
    required this.price,
    required this.place,
    required this.until,
    required this.delivery,
    required this.payment,
  });

  String get village => place[3];
  String get block => place[2];
  bool get byDealer => sellerRole == 'dealer';

  /// Days left to buy, 0 on the last day.
  int daysLeft(DateTime now) => _day(until).difference(_day(now)).inDays;

  /// Reads a saved listing; null when something needed is missing.
  static OnlineListing? fromMap(String id, Map<String, dynamic> j) {
    final place = (j['place'] as List?)?.whereType<String>().toList() ?? [];
    final until = j['until'];
    final kg = j['kg'];
    final price = j['price'];
    if (place.length != 4 || kg is! num || price is! num) return null;
    final DateTime untilDate;
    if (until is Timestamp) {
      untilDate = until.toDate();
    } else if (until is DateTime) {
      untilDate = until;
    } else {
      return null;
    }
    return OnlineListing(
      id: id,
      ownerUid: (j['ownerUid'] as String?) ?? '',
      sellerRole: j['sellerRole'] == 'dealer' ? 'dealer' : 'grower',
      listingNumber: (j['listingNumber'] as String?) ?? '',
      productType: (j['productType'] as String?) ?? '',
      kg: kg.toDouble(),
      price: price.toDouble(),
      place: place,
      until: untilDate,
      delivery: (j['delivery'] as String?) ?? '',
      payment: (j['payment'] as String?) ?? '',
    );
  }
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// The market's listings online: my active listings are put online, and
/// everyone else's are shown to buyers, updating live.
abstract class OnlineListings extends ChangeNotifier {
  static OnlineListings current = NoOnlineListings();

  /// False on the demo (tests, desktop): nothing goes online.
  bool get isOnline;

  /// Other people's listings still open, nearest first for [me]
  /// (same village, then block, then district).
  List<OnlineListing> forBuyer(List<String>? me);

  /// One of them by id.
  OnlineListing? byId(String id) {
    for (final l in forBuyer(null)) {
      if (l.id == id) return l;
    }
    return null;
  }

  /// Sorts by how close the place is to [me].
  static List<OnlineListing> nearestFirst(
    Iterable<OnlineListing> all,
    List<String>? me,
  ) {
    int closeness(OnlineListing l) {
      if (me == null || me.length != 4) return 0;
      for (var i = 3; i >= 1; i--) {
        if (l.place[i] == me[i] && l.place[i - 1] == me[i - 1]) return 3 - i;
      }
      return 3;
    }

    return all.toList()..sort((a, b) {
      final c = closeness(a).compareTo(closeness(b));
      return c != 0 ? c : a.price.compareTo(b.price);
    });
  }
}

/// No server: an empty online market.
class NoOnlineListings extends OnlineListings {
  NoOnlineListings([this.listings = const []]);

  /// Listings to show (tests).
  final List<OnlineListing> listings;

  @override
  bool get isOnline => false;

  @override
  List<OnlineListing> forBuyer(List<String>? me) => OnlineListings.nearestFirst(
    listings.where((l) => l.until.isAfter(DateTime.now())),
    me,
  );
}

/// Firestore: listings/{uid_listingId}.
class FirebaseOnlineListings extends OnlineListings {
  FirebaseOnlineListings() {
    _authSub = _auth.authStateChanges().listen(_watch);
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _sync());
  }

  final _auth = FirebaseAuth.instance;
  CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance.collection('listings');

  StreamSubscription<User?>? _authSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  Timer? _timer;

  String? _uid;
  bool _loaded = false;
  List<OnlineListing> _others = [];

  /// My listings online: doc id → what was sent (sig).
  Map<String, String> _mine = {};

  /// Writes the server refused, so the same one isn't sent again and again.
  final Map<String, String> _refused = {};

  @override
  bool get isOnline => true;

  @override
  List<OnlineListing> forBuyer(List<String>? me) => OnlineListings.nearestFirst(
    _others.where((l) => l.until.isAfter(DateTime.now())),
    me,
  );

  /// Signed in (or out): follow the open listings as this person.
  void _watch(User? user) {
    _sub?.cancel();
    _sub = null;
    _uid = user?.uid;
    _loaded = false;
    _others = [];
    _mine = {};
    _refused.clear();
    notifyListeners();
    if (user == null) return;
    _sub = _col.where('status', isEqualTo: 'active').snapshots().listen((snap) {
      final others = <OnlineListing>[];
      final mine = <String, String>{};
      for (final d in snap.docs) {
        final j = d.data();
        if (j['ownerUid'] == _uid) {
          mine[d.id] = (j['sig'] as String?) ?? '';
        } else if (OnlineListing.fromMap(d.id, j) case final l?) {
          others.add(l);
        }
      }
      _others = others;
      _mine = mine;
      _loaded = true;
      notifyListeners();
    }, onError: (Object e) => debugPrint('Listings not loaded: $e'));
  }

  /// Puts my active listings online and takes down the ones that ended.
  /// Only when the signed-in number, the account and the books on the
  /// phone all match, so one number's listings never go up as another's.
  void _sync() {
    final user = _auth.currentUser;
    final accounts = AccountService.instance;
    final a = accounts.account;
    if (!_loaded || user == null || user.uid != _uid) return;
    if (!accounts.signedIn || a == null) return;
    if (user.phoneNumber != '+91${a.phone}') return;
    if (AppStorage.instance.owner != a.phone) return;

    final now = DateTime.now();
    final want = <String, Map<String, dynamic>>{};
    for (final l in GrowerInventoryService.instance.listings) {
      if (l.status != ListingStatus.active) continue;
      // Held for one buyer (an offer on their wanted post): not public.
      if (l.terms?.visibility == ListingVisibility.chosenBuyers) continue;
      final until =
          l.terms?.availableUntil ?? l.listedAt.add(const Duration(days: 7));
      if (!until.isAfter(now)) continue;
      final safeId = l.listingId.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '-');
      final data = <String, dynamic>{
        'ownerUid': user.uid,
        'sellerRole': a.role.name,
        'listingNumber': l.displayId.length > 20
            ? l.displayId.substring(0, 20)
            : l.displayId,
        'productType': l.productType,
        'kg': l.listedQuantity,
        'price': l.askingPrice,
        'place': a.place,
        'until': Timestamp.fromDate(until),
        'delivery': (l.terms?.delivery ?? DeliveryOption.buyerPicksUp).label,
        'payment': (l.terms?.paymentTiming ?? PaymentTiming.onPickup).label,
        'status': 'active',
      };
      data['sig'] = [
        a.role.name,
        l.productType,
        l.listedQuantity,
        l.askingPrice,
        a.place.join('/'),
        until.millisecondsSinceEpoch,
        data['delivery'],
        data['payment'],
      ].join('|');
      want['${user.uid}_$safeId'] = data;
    }

    for (final MapEntry(key: id, value: data) in want.entries) {
      final sig = data['sig'] as String;
      if (_mine[id] == sig || _refused[id] == sig) continue;
      _mine[id] = sig;
      unawaited(
        _col
            .doc(id)
            .set({...data, 'updatedAt': FieldValue.serverTimestamp()})
            .catchError((Object e) {
              _refused[id] = sig;
              debugPrint('Listing not put online: $e');
            }),
      );
    }
    for (final id in _mine.keys.toList()) {
      if (want.containsKey(id)) continue;
      _mine.remove(id);
      unawaited(
        _col.doc(id).delete().catchError((Object e) {
          debugPrint('Listing not taken down: $e');
        }),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _authSub?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}
