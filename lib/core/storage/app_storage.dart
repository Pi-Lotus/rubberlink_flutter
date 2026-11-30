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

  /// What each slot last held on the device, to skip saves with no change.
  final Map<String, String> _saved = {};
  Timer? _ticker;
  AppLifecycleListener? _lifecycle;
  bool _saving = false;

  bool get isReady => _prefs != null;

  /// Loads saved data into the services, then starts watching for changes.
  /// A damaged slot starts empty; the others still load.
  Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('Saving is not available on this device: $e');
      return;
    }
    for (final slot in _slots) {
      final raw = _prefs!.getString(_prefix + slot.key);
      if (raw == null) continue;
      try {
        final decoded = jsonDecode(raw);
        final data = decoded is Map ? decoded['data'] : null;
        if (data is Map) {
          slot.import(Map<String, dynamic>.from(data));
          _saved[slot.key] = raw;
        }
      } catch (e) {
        debugPrint('Saved ${slot.key} could not be read, starting empty: $e');
        slot.clear();
      }
    }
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

  /// Writes every slot whose data changed since the last save.
  Future<void> saveNow() async {
    final prefs = _prefs;
    if (prefs == null || _saving) return;
    _saving = true;
    try {
      for (final slot in _slots) {
        final raw = jsonEncode({'v': version, 'data': slot.export()});
        if (_saved[slot.key] == raw) continue;
        await prefs.setString(_prefix + slot.key, raw);
        _saved[slot.key] = raw;
      }
    } catch (e) {
      debugPrint('Could not save: $e');
    } finally {
      _saving = false;
    }
  }

  /// Wipes everything saved and empties the app, back to a fresh start.
  Future<void> clearAll() async {
    for (final slot in _slots) {
      slot.clear();
      await _prefs?.remove(_prefix + slot.key);
    }
    _saved.clear();
  }

  /// Stops watching (used by tests).
  void dispose() {
    _ticker?.cancel();
    _ticker = null;
    _lifecycle?.dispose();
    _lifecycle = null;
  }
}
