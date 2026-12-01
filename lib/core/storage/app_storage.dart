import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/account_service.dart';
import '../../services/cashbook_service.dart';
import '../../services/expense_service.dart';
import '../../services/grower_inventory_service.dart';
import '../../services/market_rates.dart';
import '../../services/market_service.dart';
import '../../services/purchase_service.dart';
import '../../services/sales_service.dart';
import '../../services/tapper_service.dart';
import '../../services/transport_service.dart';
import 'codecs.dart';

/// One part of the app that is saved in its own slot.
class _Slot {
  final String key;
  final Json Function() export;
  final void Function(Json) import;
  final void Function() clear;

  const _Slot(this.key, this.export, this.import, this.clear);

  /// The account and settings belong to the phone; everything else (the
  /// books) belongs to the signed-in number.
  bool get perNumber => key != 'account' && key != 'settings';
}

/// Saves the app's data on the device (shared_preferences: Android, Windows,
/// web) and loads it back at start-up.
///
/// Each part is a JSON slot `{"v": 1, "data": {...}}`. Changes are picked up
/// by a light check every second, and saved straight away when the app goes
/// to the background, so services don't each need to call save.
class AppStorage {
  AppStorage._();

  static final AppStorage instance = AppStorage._();

  static const version = 1;
  static const _prefix = 'rubberlink.';

  final List<_Slot> _slots = [
    _Slot(
      'stock',
      GrowerInventoryService.instance.exportState,
      GrowerInventoryService.instance.importState,
      GrowerInventoryService.instance.clearAll,
    ),
    _Slot(
      'sales',
      SalesService.instance.exportState,
      SalesService.instance.importState,
      SalesService.instance.clearAll,
    ),
    _Slot(
      'purchases',
      PurchaseService.instance.exportState,
      PurchaseService.instance.importState,
      PurchaseService.instance.clearAll,
    ),
    _Slot(
      'tappers',
      TapperService.instance.exportState,
      TapperService.instance.importState,
      TapperService.instance.clearAll,
    ),
    _Slot(
      'expenses',
      ExpenseService.instance.exportState,
      ExpenseService.instance.importState,
      ExpenseService.instance.clearAll,
    ),
    _Slot(
      'express',
      TransportService.instance.exportState,
      TransportService.instance.importState,
      TransportService.instance.clearAll,
    ),
    _Slot(
      'account',
      AccountService.instance.exportState,
      AccountService.instance.importState,
      AccountService.instance.clearAll,
    ),
    _Slot(
      'market',
      MarketService.instance.exportState,
      MarketService.instance.importState,
      MarketService.instance.clearAll,
    ),
    _Slot(
      'cashbook',
      CashbookService.instance.exportState,
      CashbookService.instance.importState,
      CashbookService.instance.clearAll,
    ),
    _Slot('settings', () => {'market': MarketRates.selected}, (j) {
      final m = j['market'];
      if (m is String && MarketRates.markets.contains(m)) {
        MarketRates.selected = m;
      }
    }, () => MarketRates.selected = MarketRates.markets.first),
  ];

  SharedPreferences? _prefs;

  /// The number whose books are loaded (null before anyone signs up).
  String? _owner;

  /// What each key last held on the device, to skip saves with no change.
  final Map<String, String> _saved = {};
  Timer? _ticker;
  AppLifecycleListener? _lifecycle;
  bool _saving = false;
  bool _clearing = false;

  bool get isReady => _prefs != null;

  /// The number whose books are loaded now.
  String? get owner => _owner;

  /// Where a slot is kept: "rubberlink.sales" for the phone, or
  /// "rubberlink.9812345621.sales" for one number's books.
  String _key(_Slot s, [String? owner]) {
    final o = owner ?? _owner;
    return s.perNumber && o != null ? '$_prefix$o.${s.key}' : _prefix + s.key;
  }

  /// Loads saved data into the services, then starts watching for changes.
  /// A damaged slot starts empty; the others still load.
  Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('Saving is not available on this device: $e');
      return;
    }
    // The account first: it says whose books to load.
    for (final slot in _slots.where((s) => !s.perNumber)) {
      _load(slot);
    }
    _owner = AccountService.instance.account?.phone;
    _moveOldBooks();
    for (final slot in _slots.where((s) => s.perNumber)) {
      _load(slot);
    }
    AccountService.instance.addListener(_accountChanged);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => saveNow());
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden ||
            state == AppLifecycleState.detached) {
          saveNow();
        }
      },
    );
  }

  /// Reads one slot into its service. Nothing saved, or damaged: empty.
  void _load(_Slot slot) {
    final key = _key(slot);
    final raw = _prefs?.getString(key);
    if (raw == null) {
      slot.clear();
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      final data = decoded is Map ? decoded['data'] : null;
      if (data is! Map) throw const FormatException('no data');
      slot.import(Map<String, dynamic>.from(data));
      _saved[key] = raw;
    } catch (e) {
      debugPrint('Saved ${slot.key} could not be read, starting empty: $e');
      slot.clear();
    }
  }

  /// Books saved before they were kept per number belong to the account
  /// that was on the phone then: move them under its number, once.
  void _moveOldBooks() {
    final prefs = _prefs;
    final o = _owner;
    if (prefs == null || o == null) return;
    for (final slot in _slots.where((s) => s.perNumber)) {
      final old = _prefix + slot.key;
      final raw = prefs.getString(old);
      if (raw == null) continue;
      if (prefs.getString(_key(slot)) == null) {
        unawaited(prefs.setString(_key(slot), raw));
      }
      unawaited(prefs.remove(old));
    }
  }

  /// Another number signed in (or signed up) on this phone: put away the
  /// books of the last one and load this one's.
  void _accountChanged() {
    if (_clearing || _prefs == null) return;
    final to = AccountService.instance.account?.phone;
    if (to == null || to == _owner) return;
    if (_owner != null) _writeBooks();
    _owner = to;
    for (final slot in _slots.where((s) => s.perNumber)) {
      _load(slot);
    }
  }

  /// Saves the loaded books straight away (shared_preferences keeps the
  /// value in memory at once; the disk write follows).
  void _writeBooks() {
    final prefs = _prefs!;
    for (final slot in _slots.where((s) => s.perNumber)) {
      final key = _key(slot);
      final raw = jsonEncode({'v': version, 'data': slot.export()});
      if (_saved[key] == raw) continue;
      unawaited(prefs.setString(key, raw));
      _saved[key] = raw;
    }
  }

  /// Writes every slot whose data changed since the last save.
  Future<void> saveNow() async {
    final prefs = _prefs;
    if (prefs == null || _saving) return;
    _saving = true;
    try {
      for (final slot in _slots) {
        // Key and data taken together, so a number change can't mix them.
        final owner = _owner;
        final key = _key(slot);
        final raw = jsonEncode({'v': version, 'data': slot.export()});
        if (_saved[key] == raw) continue;
        _saved[key] = raw;
        await prefs.setString(key, raw);
        if (slot.perNumber && owner != null) {
          onBookSaved?.call(owner, slot.key, raw); // for the online backup
        }
      }
    } catch (e) {
      debugPrint('Could not save: $e');
    } finally {
      _saving = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Backup

  /// Called after one of a number's books is saved on the phone:
  /// (number, book, saved text). Set at start-up for the online backup.
  static void Function(String phone, String book, String raw)? onBookSaved;

  /// The names of the books kept per number.
  List<String> get bookNames => [
    for (final s in _slots)
      if (s.perNumber) s.key,
  ];

  /// True when this phone has any books saved for [phone].
  bool hasBooksFor(String phone) =>
      _prefs?.getKeys().any((k) => k.startsWith('$_prefix$phone.')) ?? false;

  /// The loaded number's books as saved (book → text), for a full backup.
  Map<String, String> currentBooks() => {
    for (final s in _slots)
      if (s.perNumber) s.key: jsonEncode({'v': version, 'data': s.export()}),
  };

  /// Puts books from a backup on the phone for [phone]; they load when
  /// that number signs in. Unknown book names are skipped.
  Future<void> putBooks(String phone, Map<String, String> books) async {
    final prefs = _prefs;
    if (prefs == null) throw StateError('Saving isn’t available here.');
    final names = bookNames.toSet();
    for (final MapEntry(key: book, value: raw) in books.entries) {
      if (!names.contains(book)) continue;
      final key = '$_prefix$phone.$book';
      _saved.remove(key);
      await prefs.setString(key, raw);
    }
    // Already this number's books on screen: load them now.
    if (_owner == phone) {
      for (final slot in _slots.where((s) => s.perNumber)) {
        _load(slot);
      }
    }
  }

  /// Wipes everything saved on this phone (every number's books too) and
  /// empties the app, back to a fresh start.
  Future<void> clearAll() async {
    _clearing = true;
    try {
      for (final slot in _slots) {
        slot.clear();
      }
      _owner = null;
      _saved.clear();
      final prefs = _prefs;
      if (prefs != null) {
        for (final k in prefs.getKeys().where((k) => k.startsWith(_prefix))) {
          await prefs.remove(k);
        }
      }
    } finally {
      _clearing = false;
    }
  }

  /// Stops watching (used by tests).
  void dispose() {
    _ticker?.cancel();
    _ticker = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    AccountService.instance.removeListener(_accountChanged);
  }
}
