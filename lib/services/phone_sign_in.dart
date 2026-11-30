import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'account_service.dart';

/// Phone sign-in and the online copy of the account.
///
/// On Android with Firebase running, codes come by SMS (or instantly for
/// the test numbers set in the Firebase console) and the account is saved
/// in Firestore at users/{uid}. Everywhere else (tests, desktop) a demo
/// takes any 6 digits and keeps the account on the phone only.
abstract class PhoneSignIn {
  static PhoneSignIn current = DemoPhoneSignIn();

  /// Sends a code to [phone] (10 digits, India). Returns true when the
  /// phone confirmed itself without a code (Android can read the SMS).
  Future<bool> sendCode(String phone);

  /// Checks the 6-digit code.
  Future<void> verify(String code);

  /// The saved account for the signed-in number, if there is one.
  Future<Account?> loadAccount(String phone);

  /// Saves the account online. Changes made offline are sent later.
  Future<void> saveAccount(Account a);

  Future<void> signOut();

  /// True for the demo (no real SMS, nothing online).
  bool get isDemo;
}

/// No server: any 6 digits work; the account stays on this phone.
class DemoPhoneSignIn implements PhoneSignIn {
  @override
  bool get isDemo => true;

  @override
  Future<bool> sendCode(String phone) async {
    AccountService.checkPhone(phone);
    return false;
  }

  @override
  Future<void> verify(String code) async => AccountService.checkCode(code);

  @override
  Future<Account?> loadAccount(String phone) async {
    final a = AccountService.instance.account;
    return a != null && AccountService.instance.knows(phone) ? a : null;
  }

  @override
  Future<void> saveAccount(Account a) async {}

  @override
  Future<void> signOut() async {}
}

/// Firebase Authentication (phone) and Firestore.
class FirebasePhoneSignIn implements PhoneSignIn {
  final _auth = FirebaseAuth.instance;
  String? _verificationId;
  int? _resendToken;

  @override
  bool get isDemo => false;

  static String _e164(String phone) => '+91${AccountService.checkPhone(phone)}';

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      FirebaseFirestore.instance.collection('users').doc(uid);

  @override
  Future<bool> sendCode(String phone) {
    final number = _e164(phone);
    final done = Completer<bool>();
    _auth
        .verifyPhoneNumber(
          phoneNumber: number,
          forceResendingToken: _resendToken,
          timeout: const Duration(seconds: 60),
          // Android read the SMS itself: signed in, no code to type.
          verificationCompleted: (cred) async {
            try {
              await _auth.signInWithCredential(cred);
              if (!done.isCompleted) done.complete(true);
            } catch (e) {
              if (!done.isCompleted) done.completeError(_friendly(e));
            }
          },
          verificationFailed: (e) {
            if (!done.isCompleted) done.completeError(_friendly(e));
          },
          codeSent: (id, token) {
            _verificationId = id;
            _resendToken = token;
            if (!done.isCompleted) done.complete(false);
          },
          codeAutoRetrievalTimeout: (id) => _verificationId = id,
        )
        .catchError((Object e) {
          if (!done.isCompleted) done.completeError(_friendly(e));
        });
    return done.future;
  }

  @override
  Future<void> verify(String code) async {
    AccountService.checkCode(code);
    final id = _verificationId;
    if (id == null) throw StateError('Send the code again.');
    try {
      await _auth.signInWithCredential(
        PhoneAuthProvider.credential(
          verificationId: id,
          smsCode: code.replaceAll(RegExp(r'\D'), ''),
        ),
      );
    } catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<Account?> loadAccount(String phone) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Not signed in. Try the code again.');
    try {
      final snap = await _doc(user.uid).get();
      final j = snap.data();
      if (j == null) return null;
      final place = (j['place'] as List?)?.whereType<String>().toList() ?? [];
      if (place.length != 4) return null;
      return Account(
        phone: AccountService.checkPhone(phone),
        role: j['role'] == 'dealer' ? UserRole.dealer : UserRole.grower,
        name: (j['name'] as String?) ?? '',
        extra1: (j['extra1'] as String?) ?? '',
        extra2: (j['extra2'] as String?) ?? '',
        place: place,
        showNumber: j['showNumber'] == true,
        roleChanged: j['roleChanged'] == true,
      );
    } catch (e) {
      throw StateError('Couldn’t load your account. Check the internet.');
    }
  }

  @override
  Future<void> saveAccount(Account a) async {
    final user = _auth.currentUser;
    if (user == null) return;
    // Not awaited past the local write: offline, Firestore keeps it and
    // sends it when the internet is back.
    unawaited(
      _doc(user.uid)
          .set({
            'phone': '+91${a.phone}',
            'role': a.role.name,
            'name': a.name,
            'extra1': a.extra1,
            'extra2': a.extra2,
            'place': a.place,
            'showNumber': a.showNumber,
            'roleChanged': a.roleChanged,
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .catchError((Object e) => debugPrint('Account not saved online: $e')),
    );
  }

  @override
  Future<void> signOut() => _auth.signOut();

  /// Plain words for the usual sign-in problems.
  static StateError _friendly(Object e) {
    if (e is StateError) return e;
    final code = e is FirebaseAuthException ? e.code : '';
    return StateError(switch (code) {
      'invalid-verification-code' => 'That code is wrong. Check the SMS.',
      'session-expired' ||
      'code-expired' => 'The code expired. Send a new one.',
      'invalid-phone-number' => 'Enter your 10-digit mobile number.',
      'too-many-requests' => 'Too many tries. Wait a while and try again.',
      'network-request-failed' => 'No internet. Check it and try again.',
      'quota-exceeded' => 'SMS limit reached for today. Try later.',
      _ => 'Couldn’t sign in. Try again.',
    });
  }
}
