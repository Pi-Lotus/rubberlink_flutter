import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'account_service.dart';

/// A dealer's post: "I want this much of this grade, up to this price".
/// No name or number: those show once a deal is made.
class OnlineWantedPost {
  final String id;
  final String ownerUid;
  final String productType;
  final double kg;
  final double maxPrice;

  /// The dealer's place: state, district, block, village.
  final List<String> place;
  final DateTime until;
  final bool open;
  final DateTime createdAt;

  const OnlineWantedPost({
    required this.id,
    required this.ownerUid,
    required this.productType,
    required this.kg,
    required this.maxPrice,
    required this.place,
    required this.until,
    this.open = true,
    required this.createdAt,
  });

  String get village => place[3];
  String get block => place[2];

  /// Days left, 0 on the last day.
  int daysLeft(DateTime now) => DateTime(
    until.year,
    until.month,
    until.day,
  ).difference(DateTime(now.year, now.month, now.day)).inDays;

  static OnlineWantedPost? fromMap(String id, Map<String, dynamic> j) {
    final place = (j['place'] as List?)?.whereType<String>().toList() ?? [];
    final kg = j['kg'];
    final max = j['maxPrice'];
    DateTime? date(Object? v) => switch (v) {
      Timestamp t => t.toDate(),
      DateTime d => d,
      _ => null,
    };
    final until = date(j['until']);
    if (place.length != 4 || kg is! num || max is! num || until == null) {
      return null;
    }
    return OnlineWantedPost(
      id: id,
      ownerUid: (j['ownerUid'] as String?) ?? '',
      productType: (j['productType'] as String?) ?? '',
      kg: kg.toDouble(),
      maxPrice: max.toDouble(),
      place: place,
      until: until,
      open: j['status'] == 'open',
      createdAt: date(j['createdAt']) ?? DateTime.now(),
    );
  }
}

/// Wanted posts online: dealers post and close them; sellers (growers, and
/// dealers too) see everyone else's open ones, nearest first.
abstract class OnlineWanted extends ChangeNotifier {
  static OnlineWanted current = NoOnlineWanted();

  bool get isOnline;

  String? get myUid;

  /// Open posts (mine and others').
  List<OnlineWantedPost> get posts;

  @protected
  Future<String> create(Map<String, dynamic> data);

  @protected
  Future<void> closePost(String id);

  OnlineWantedPost? byId(String id) {
    for (final p in posts) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// My open posts, newest first.
  List<OnlineWantedPost> mine() =>
      posts.where((p) => p.ownerUid == myUid && p.open).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  /// Others' open posts still running, nearest to [me] first.
  List<OnlineWantedPost> forSeller(List<String>? me) {
    final now = DateTime.now();
    int closeness(OnlineWantedPost p) {
      if (me == null || me.length != 4) return 0;
      for (var i = 3; i >= 1; i--) {
        if (p.place[i] == me[i] && p.place[i - 1] == me[i - 1]) return 3 - i;
      }
      return 3;
    }

    return posts
        .where((p) => p.open && p.ownerUid != myUid && p.until.isAfter(now))
        .toList()
      ..sort((a, b) {
        final c = closeness(a).compareTo(closeness(b));
        return c != 0 ? c : b.maxPrice.compareTo(a.maxPrice);
      });
  }

  /// A dealer posts what they want, for [days] days.
  Future<String> post({
    required String productType,
    required double kg,
    required double maxPrice,
    int days = 7,
  }) async {
    final a = AccountService.instance.account;
    if (a == null || !AccountService.instance.signedIn || myUid == null) {
      throw StateError('Sign in first.');
    }
    if (a.isGrower) throw StateError('Growers sell; only dealers buy.');
    if (productType.trim().isEmpty) throw StateError('Pick a grade.');
    if (kg <= 0) throw StateError('Enter how much you want.');
    if (kg > 100000) throw StateError('That’s too much for one post.');
    if (maxPrice <= 0) throw StateError('Enter your top price per kg.');
    if (maxPrice > 10000) throw StateError('That price looks wrong.');
    if (days < 1 || days > 30) throw StateError('Pick 1 to 30 days.');
    final now = DateTime.now();
    return create({
      'ownerUid': myUid,
      'buyerRole': 'dealer',
      'productType': productType,
      'kg': kg,
      'maxPrice': maxPrice,
      'place': a.place,
      'until': DateTime(now.year, now.month, now.day + days, 18),
      'status': 'open',
    });
  }

  /// The dealer has enough: no more offers.
  Future<void> close(String id) async {
    final p = byId(id);
    if (p == null || p.ownerUid != myUid) throw StateError('Post not found.');
    await closePost(id);
  }
}

/// No server: no wanted posts online.
class NoOnlineWanted extends OnlineWanted {
  NoOnlineWanted([this.list = const []]);

  /// Posts to show (tests).
  final List<OnlineWantedPost> list;

  @override
  bool get isOnline => false;

  @override
  String? get myUid => null;

  @override
  List<OnlineWantedPost> get posts => list;

  @override
  Future<String> create(Map<String, dynamic> data) =>
      throw StateError('Not online.');

  @override
  Future<void> closePost(String id) => throw StateError('Not online.');
}

/// Firestore: wanted/{id}, the open ones, live.
class FirebaseOnlineWanted extends OnlineWanted {
  FirebaseOnlineWanted() {
    _authSub = _auth.authStateChanges().listen(_watch);
  }

  final _auth = FirebaseAuth.instance;
  CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance.collection('wanted');

  StreamSubscription<User?>? _authSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  String? _uid;
  List<OnlineWantedPost> _posts = [];

  @override
  bool get isOnline => true;

  @override
  String? get myUid => _uid;

  @override
  List<OnlineWantedPost> get posts => _posts;

  void _watch(User? user) {
    _sub?.cancel();
    _sub = null;
    _uid = user?.uid;
    _posts = [];
    notifyListeners();
    if (user == null) return;
    _sub = _col.where('status', isEqualTo: 'open').snapshots().listen((snap) {
      _posts = [
        for (final d in snap.docs) ?OnlineWantedPost.fromMap(d.id, d.data()),
      ];
      notifyListeners();
    }, onError: (Object e) => debugPrint('Wanted posts not loaded: $e'));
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
  Future<void> closePost(String id) => _send(
    _col.doc(id).update({
      'status': 'closed',
      'updatedAt': FieldValue.serverTimestamp(),
    }),
  );

  Future<void> _send(Future<void> write) async {
    try {
      await write.timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw StateError(
        'Slow internet. It will go through when you’re back online.',
      );
    } on FirebaseException catch (e) {
      debugPrint('Wanted post not saved: $e');
      throw StateError(
        e.code == 'unavailable'
            ? 'No internet. Check it and try again.'
            : 'Couldn’t save. Try again.',
      );
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}
