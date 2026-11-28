import '../core/storage/codecs.dart';
import '../models/tapper.dart';

/// Tappers and the record of what was paid to them (wages, advances,
/// bonuses). No amount owed is kept. Saved on the device by AppStorage.
class TapperService {
  TapperService._();

  static final TapperService instance = TapperService._();

  static const paymentMethods = ['Cash', 'UPI'];

  /// What a payment can be, in the order the pay sheet shows them.
  static const paymentKinds = [
    TapperEntryKind.paid,
    TapperEntryKind.advance,
    TapperEntryKind.bonus,
  ];

  final List<Tapper> _tappers = [];
  final List<TapperEntry> _entries = [];
  int _lastId = 0;

  // Saving on the device.
  Json exportState() => {
    'tappers': [for (final t in _tappers) tapperToJson(t)],
    'entries': [for (final e in _entries) tapperEntryToJson(e)],
    'last': _lastId,
  };

  void importState(Json j) {
    clearAll();
    _tappers.addAll(readList(j['tappers']).map(tapperFromJson));
    _entries.addAll(readList(j['entries']).map(tapperEntryFromJson));
    _lastId = readInt(j['last']);
  }

  void clearAll() {
    _tappers.clear();
    _entries.clear();
    _lastId = 0;
  }

  String _nextId(String prefix) => '$prefix${++_lastId}';

  List<Tapper> get tappers => List.unmodifiable(_tappers);

  Tapper? tapperById(String id) {
    for (final t in _tappers) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Newest first.
  List<TapperEntry> entriesFor(String tapperId) =>
      _entries.where((e) => e.tapperId == tapperId).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  /// This tapper's payments (wages, advances, bonuses), newest first.
  List<TapperEntry> paymentsFor(String tapperId) =>
      entriesFor(tapperId).where((e) => e.isPayment).toList();

  /// The latest payment to this tapper, or null.
  TapperEntry? lastPayment(String tapperId) {
    final list = paymentsFor(tapperId);
    return list.isEmpty ? null : list.first;
  }

  static bool _sameMonth(DateTime a, DateTime month) =>
      a.year == month.year && a.month == month.month;

  /// Paid to this tapper in [month] (any day of it).
  double paidInMonth(String tapperId, DateTime month) =>
      paymentsFor(tapperId)
          .where((e) => _sameMonth(e.date, month))
          .fold<double>(0, (t, e) => t + e.amount);

  /// Paid to this tapper in all.
  double paidInAll(String tapperId) =>
      paymentsFor(tapperId).fold<double>(0, (t, e) => t + e.amount);

  /// Every payment to every tapper with the tapper, newest first.
  List<(TapperEntry, Tapper)> allPayments() => [
    for (final e in _entries)
      if (e.isPayment)
        if (tapperById(e.tapperId) case final t?) (e, t),
  ]..sort((a, b) => b.$1.date.compareTo(a.$1.date));

  /// Next register number, e.g. TAP-0004. Numbers are never reused.
  String get nextRegNo {
    var max = 0;
    for (final t in _tappers) {
      final n = int.tryParse(t.regNo.replaceAll(RegExp(r'\D'), '')) ?? 0;
      if (n > max) max = n;
    }
    return 'TAP-${(max + 1).toString().padLeft(4, '0')}';
  }

  /// Register number to show; older records without one get one by order.
  String regNoOf(Tapper t) {
    if (t.regNo.isNotEmpty) return t.regNo;
    final i = _tappers.indexWhere((x) => x.id == t.id);
    return 'TAP-${(i + 1).toString().padLeft(4, '0')}';
  }

  List<Tapper> get working => _tappers.where((t) => t.isActive).toList();
  List<Tapper> get leftTappers => _tappers.where((t) => !t.isActive).toList();

  /// Enters a tapper in the register. [details] fills the other fields.
  Tapper addTapper({
    required String name,
    String? phone,
    Tapper Function(Tapper)? details,
  }) {
    final clean = name.trim();
    if (clean.isEmpty) throw StateError('Enter the tapper’s name.');
    if (_tappers.any((t) => t.name.toLowerCase() == clean.toLowerCase())) {
      throw StateError('You already have a tapper with this name.');
    }
    var tapper = Tapper(
      id: _nextId('T'),
      regNo: nextRegNo,
      name: clean,
      phone: (phone ?? '').trim().isEmpty ? null : phone!.trim(),
      addedOn: DateTime.now(),
    );
    if (details != null) tapper = details(tapper);
    _tappers.add(tapper);
    return tapper;
  }

  /// Saves edits to a tapper's record (same id and register number).
  Tapper updateTapper(Tapper updated) {
    final i = _tappers.indexWhere((t) => t.id == updated.id);
    if (i == -1) throw StateError('Tapper not found.');
    final name = updated.name.trim();
    if (name.isEmpty) throw StateError('Enter the tapper’s name.');
    if (_tappers.any(
      (t) => t.id != updated.id && t.name.toLowerCase() == name.toLowerCase(),
    )) {
      throw StateError('You already have a tapper with this name.');
    }
    return _tappers[i] = updated.copyWith(name: name);
  }

  /// Marks a tapper as left. They stay in the register with their history.
  Tapper markLeft(String id, {required DateTime on, String? reason}) {
    final t = tapperById(id)!;
    final r = (reason ?? '').trim();
    return updateTapper(
      t.copyWith(leftOn: () => on, leftReason: () => r.isEmpty ? null : r),
    );
  }

  /// Takes a tapper back on.
  Tapper rejoin(String id) => updateTapper(
    tapperById(id)!.copyWith(leftOn: () => null, leftReason: () => null),
  );

  /// Records a payment to a tapper: wages, an advance or a bonus, paid by
  /// Cash or UPI on [date] (today when not given).
  TapperEntry pay(
    String tapperId, {
    required double amount,
    required String method,
    TapperEntryKind kind = TapperEntryKind.paid,
    DateTime? date,
  }) {
    if (tapperById(tapperId) == null) throw StateError('Tapper not found.');
    if (amount <= 0) throw StateError('Enter the amount paid.');
    if (kind == TapperEntryKind.wages) {
      throw ArgumentError('A payment is wages, an advance or a bonus.');
    }
    final now = DateTime.now();
    // Today keeps the exact time, so the newest payment stays on top; an
    // earlier day gets the current time of day.
    final today =
        date == null ||
        (date.year == now.year &&
            date.month == now.month &&
            date.day == now.day);
    final entry = TapperEntry(
      id: _nextId('P'),
      tapperId: tapperId,
      kind: kind,
      amount: amount,
      date: today
          ? now
          : DateTime(date.year, date.month, date.day, now.hour, now.minute),
      method: method,
    );
    _entries.add(entry);
    return entry;
  }
}
