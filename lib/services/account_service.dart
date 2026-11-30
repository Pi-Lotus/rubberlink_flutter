import 'package:flutter/foundation.dart';

import '../core/places.dart';
import '../core/storage/codecs.dart';

enum UserRole { grower, dealer }

/// Who uses the app on this phone.
class Account {
  final String phone; // 10 digits
  final UserRole role;
  final String name;

  /// Farm name (grower) or business name (dealer). Optional.
  final String extra1;

  /// Trees tapped (grower) or trade licence no. (dealer). Optional.
  final String extra2;

  /// State, district, block, village.
  final List<String> place;
  final bool showNumber;

  /// The role can be changed once.
  final bool roleChanged;

  const Account({
    required this.phone,
    required this.role,
    required this.name,
    this.extra1 = '',
    this.extra2 = '',
    required this.place,
    this.showNumber = false,
    this.roleChanged = false,
  });

  bool get isGrower => role == UserRole.grower;
  String get village => place[3];
  String get placeShort => '${place[3]}, ${place[1]}';

  /// "98123 45621".
  String get phoneShown => phone.length == 10
      ? '${phone.substring(0, 5)} ${phone.substring(5)}'
      : phone;

  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  String get initials => name
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .take(2)
      .map((w) => w[0].toUpperCase())
      .join();

  Account copyWith({
    UserRole? role,
    String? extra1,
    String? extra2,
    List<String>? place,
    bool? showNumber,
    bool? roleChanged,
  }) => Account(
    phone: phone,
    role: role ?? this.role,
    name: name,
    extra1: extra1 ?? this.extra1,
    extra2: extra2 ?? this.extra2,
    place: place ?? this.place,
    showNumber: showNumber ?? this.showNumber,
    roleChanged: roleChanged ?? this.roleChanged,
  );
}

/// The account on this phone and whether it's signed in. Saved by
/// AppStorage.
///
/// Phone sign-in by SMS code needs the online server, so for now the code
/// step accepts any 6 digits (a demo) and everything stays on the phone.
class AccountService extends ChangeNotifier {
  AccountService._();

  static final AccountService instance = AccountService._();

  Account? _account;
  bool _signedIn = false;

  Account? get account => _account;
  bool get signedIn => _signedIn && _account != null;

  Json exportState() => {
    'signedIn': _signedIn,
    if (_account case final a?)
      'account': {
        'phone': a.phone,
        'role': a.role.name,
        'name': a.name,
        'extra1': a.extra1,
        'extra2': a.extra2,
        'place': a.place,
        'showNumber': a.showNumber,
        'roleChanged': a.roleChanged,
      },
  };

  void importState(Json j) {
    _account = null;
    _signedIn = false;
    final a = j['account'];
    if (a is Map) {
      final place = readStrings(a['place']);
      if (place.length == 4) {
        _account = Account(
          phone: readStr(a['phone']),
          role: readEnum(UserRole.values, a['role'], UserRole.grower),
          name: readStr(a['name']),
          extra1: readStr(a['extra1']),
          extra2: readStr(a['extra2']),
          place: place,
          showNumber: readBool(a['showNumber']),
          roleChanged: readBool(a['roleChanged']),
        );
      }
    }
    _signedIn = readBool(j['signedIn']) && _account != null;
    notifyListeners();
  }

  void clearAll() {
    _account = null;
    _signedIn = false;
    notifyListeners();
  }

  static String _digits(String s) => s.replaceAll(RegExp(r'\D'), '');

  /// Checks a mobile number. Returns the 10 digits.
  static String checkPhone(String phone) {
    final d = _digits(phone);
    if (d.length != 10) throw StateError('Enter your 10-digit mobile number.');
    return d;
  }

  /// Demo code check: any 6 digits.
  static void checkCode(String code) {
    if (_digits(code).length != 6) throw StateError('Enter the 6-digit code.');
  }

  /// True when this phone already has an account for [phone]: signing in
  /// again needs no more steps.
  bool knows(String phone) => _account?.phone == _digits(phone);

  /// Signs back in to the account already on this phone.
  void signIn(String phone) {
    if (!knows(phone)) throw StateError('No account for this number.');
    _signedIn = true;
    notifyListeners();
  }

  /// Signs in with an account loaded from online (or already on the phone).
  void useAccount(Account a) {
    _account = a;
    _signedIn = true;
    notifyListeners();
  }

  /// Makes the account and signs in.
  Account create({
    required String phone,
    required UserRole role,
    required String name,
    String extra1 = '',
    String extra2 = '',
    required List<String?> place,
  }) {
    final p = checkPhone(phone);
    if (name.trim().isEmpty) throw StateError('Enter your name.');
    checkPlace(place);
    _account = Account(
      phone: p,
      role: role,
      name: name.trim(),
      extra1: extra1.trim(),
      extra2: extra2.trim(),
      place: [for (final x in place) x!],
    );
    _signedIn = true;
    notifyListeners();
    return _account!;
  }

  /// All four levels picked, and each one inside the one above.
  static void checkPlace(List<String?> place) {
    if (place.length != 4 || place.any((x) => x == null || x.isEmpty)) {
      throw StateError('Pick your village.');
    }
    for (var i = 0; i < 4; i++) {
      if (!placeOptions(i, place).contains(place[i])) {
        throw StateError('Pick your ${placeLevels[i].toLowerCase()} again.');
      }
    }
  }

  Account _need() {
    final a = _account;
    if (a == null) throw StateError('Not signed in.');
    return a;
  }

  /// Called after the account changes (place, show number, role), to save
  /// it online. Set at start-up when Firebase is running.
  static void Function(Account)? onChanged;

  void _changed() {
    notifyListeners();
    final a = _account;
    if (a != null) onChanged?.call(a);
  }

  void setPlace(List<String?> place) {
    checkPlace(place);
    _account = _need().copyWith(place: [for (final x in place) x!]);
    _changed();
  }

  void setShowNumber(bool on) {
    _account = _need().copyWith(showNumber: on);
    _changed();
  }

  /// For now (while trying out both homes): switch Grower ↔ Dealer as
  /// often as you like, keeping the details. Set to false for the "once
  /// only" rule.
  static const freeRoleSwitch = true;

  /// Grower ↔ dealer. With [freeRoleSwitch] off, once only, and the
  /// optional details (which belong to the old role) are cleared.
  void switchRole() {
    final a = _need();
    final to = a.isGrower ? UserRole.dealer : UserRole.grower;
    if (freeRoleSwitch) {
      _account = a.copyWith(role: to);
    } else {
      if (a.roleChanged) {
        throw StateError('The role can be changed only once.');
      }
      _account = a.copyWith(
        role: to,
        roleChanged: true,
        extra1: '',
        extra2: '',
      );
    }
    _changed();
  }

  /// Signs out but keeps the account and data on the phone.
  void signOut() {
    _signedIn = false;
    notifyListeners();
  }
}
