import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../core/storage/app_storage.dart';
import 'account_service.dart';

/// A private copy of your books (Khata, stock, tappers, cashbook…) online,
/// so a lost or reset phone doesn't lose them. Saved a few seconds after
/// each change; restored when you sign in on a phone without them.
abstract class BooksBackup extends ChangeNotifier {
  static BooksBackup current = NoBooksBackup();

  /// False on the demo (tests, desktop): nothing goes online.
  bool get isOnline;

  /// When this number's books were last backed up, if known.
  DateTime? get lastBackup;

  /// Changes waiting to be backed up.
  bool get waiting;

  /// Why the last backup didn't go through, if it didn't.
  String? get problem;

  /// One of [phone]'s books was saved on the phone.
  void bookSaved(String phone, String book, String raw);

  /// Backs up all books now.
  Future<void> backUpNow();

  /// Sends what's waiting before signing out (best effort).
  Future<void> beforeSignOut();

  /// When the signed-in number's backup was made, or null if there is
  /// none.
  Future<DateTime?> findBackup();

  /// The signed-in number's backed-up books (book → saved text).
  Future<Map<String, String>> download();

  /// The line shown in Account.
  String get statusLine {
    if (!isOnline) return 'Only on this phone';
    if (problem != null) return problem!;
    if (waiting) return 'Backing up…';
    final at = lastBackup;
    if (at == null) return 'Not backed up yet';
    final now = DateTime.now();
    final hm =
        '${at.hour.toString().padLeft(2, '0')}:'
        '${at.minute.toString().padLeft(2, '0')}';
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(at.year, at.month, at.day)).inDays;
    return switch (days) {
      0 => 'Backed up today $hm',
      1 => 'Backed up yesterday $hm',
      _ => 'Backed up ${at.day}/${at.month}/${at.year}',
    };
  }
}

/// No server: books stay on the phone.
class NoBooksBackup extends BooksBackup {
  @override
  bool get isOnline => false;

  @override
  DateTime? get lastBackup => null;

  @override
  bool get waiting => false;

  @override
  String? get problem => null;

  @override
  void bookSaved(String phone, String book, String raw) {}

  @override
  Future<void> backUpNow() async =>
      throw StateError('Backup needs the internet and sign-in.');

  @override
  Future<void> beforeSignOut() async {}

  @override
  Future<DateTime?> findBackup() async => null;

  @override
  Future<Map<String, String>> download() async => const {};
}

/// Firestore: users/{uid}/backup/{book}, one document per book, plus
/// "info" (when, which books).
class FirebaseBooksBackup extends BooksBackup {
  FirebaseBooksBackup() {
    _authSub = _auth.authStateChanges().listen((_) => _reset());
    AccountService.instance.addListener(_accountChanged);
  }

  final _auth = FirebaseAuth.instance;
  StreamSubscription<User?>? _authSub;

  /// Books changed and not yet sent: book → saved text.
  final Map<String, String> _dirty = {};
  Timer? _timer;
  bool _sending = false;
  DateTime? _last;
  String? _problem;

  /// The number the backup info was loaded for.
  String? _checkedFor;

  @override
  bool get isOnline => true;

  @override
  DateTime? get lastBackup => _last;

  @override
  bool get waiting => _dirty.isNotEmpty;

  @override
  String? get problem => _problem;

  CollectionReference<Map<String, dynamic>>? get _col {
    final u = _auth.currentUser;
    if (u == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(u.uid)
        .collection('backup');
  }

  /// The signed-in number, when it's also the account and the books on
  /// the phone, so one number's books never go up as another's.
  String? get _myPhone {
    final a = AccountService.instance.account;
    final u = _auth.currentUser;
    if (a == null || !AccountService.instance.signedIn || u == null) {
      return null;
    }
    if (u.phoneNumber != '+91${a.phone}') return null;
    if (AppStorage.instance.owner != a.phone) return null;
    return a.phone;
  }

  void _reset() {
    _timer?.cancel();
    _dirty.clear();
    _problem = null;
    _last = null;
    _checkedFor = null;
    notifyListeners();
    scheduleMicrotask(_check);
  }

  void _accountChanged() => scheduleMicrotask(_check);

  /// Once per number: when was it last backed up? None yet: back up
  /// everything on the phone now (first backup).
  Future<void> _check() async {
    final phone = _myPhone;
    if (phone == null || _checkedFor == phone) return;
    _checkedFor = phone;
    try {
      final at = await findBackup();
      if (_myPhone != phone) return;
      _last = at;
      notifyListeners();
      if (at == null) await backUpNow();
    } catch (e) {
      debugPrint('Backup check failed: $e');
      _checkedFor = null;
    }
  }

  @override
  void bookSaved(String phone, String book, String raw) {
    if (phone != _myPhone) return;
    _dirty[book] = raw;
    notifyListeners();
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 5), () => _send());
  }

  @override
  Future<void> backUpNow() async {
    if (_myPhone == null) throw StateError('Sign in to back up.');
    _dirty.addAll(AppStorage.instance.currentBooks());
    await _send(throwErrors: true);
  }

  @override
  Future<void> beforeSignOut() async {
    _timer?.cancel();
    try {
      await _send();
    } catch (_) {}
  }

  /// Sends what's waiting in one go.
  Future<void> _send({bool throwErrors = false}) async {
    final col = _col;
    final phone = _myPhone;
    if (_sending || col == null || phone == null || _dirty.isEmpty) return;
    _sending = true;
    final sending = Map<String, String>.of(_dirty);
    try {
      for (final MapEntry(key: book, value: raw) in sending.entries) {
        if (raw.length >= 1000000) {
          throw StateError('Your $book book is too big to back up.');
        }
      }
      final batch = FirebaseFirestore.instance.batch();
      for (final MapEntry(key: book, value: raw) in sending.entries) {
        batch.set(col.doc(book), {
          'data': raw,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      batch.set(col.doc('info'), {
        'books': AppStorage.instance.bookNames,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit().timeout(const Duration(seconds: 20));
      // Sent: drop what didn't change again meanwhile.
      for (final MapEntry(key: book, value: raw) in sending.entries) {
        if (_dirty[book] == raw) _dirty.remove(book);
      }
      _last = DateTime.now();
      _problem = null;
    } on TimeoutException {
      _problem = 'Waiting for internet to back up';
      if (throwErrors) throw StateError('No internet. Try again later.');
    } on StateError catch (e) {
      _problem = e.message;
      if (throwErrors) rethrow;
    } catch (e) {
      debugPrint('Backup failed: $e');
      _problem = 'Backup didn’t go through. It will try again.';
      if (throwErrors) throw StateError('Backup didn’t go through. Try again.');
    } finally {
      _sending = false;
      notifyListeners();
    }
  }

  @override
  Future<DateTime?> findBackup() async {
    final col = _col;
    if (col == null) return null;
    final snap = await col
        .doc('info')
        .get()
        .timeout(const Duration(seconds: 15));
    final at = snap.data()?['updatedAt'];
    return at is Timestamp ? at.toDate() : null;
  }

  @override
  Future<Map<String, String>> download() async {
    final col = _col;
    if (col == null) throw StateError('Sign in first.');
    final snap = await col.get().timeout(const Duration(seconds: 30));
    return {
      for (final d in snap.docs)
        if (d.id != 'info' && d.data()['data'] is String)
          d.id: d.data()['data'] as String,
    };
  }

  @override
  void dispose() {
    _timer?.cancel();
    _authSub?.cancel();
    AccountService.instance.removeListener(_accountChanged);
    super.dispose();
  }
}
