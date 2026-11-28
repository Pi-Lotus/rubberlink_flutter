import '../core/storage/codecs.dart';
import '../models/expense.dart';

/// Farm expenses (fertiliser, acid, tools…). Saved on the device by
/// AppStorage. Tapper wages are kept in the wages book, not here.
class ExpenseService {
  ExpenseService._();

  static final ExpenseService instance = ExpenseService._();

  /// Shown first in the expense name list.
  static const usedOftenNames = ['Fertiliser', 'Acid', 'Tools'];
  static const _moreNames = [
    'Rain guard',
    'Smoke house fuel',
    'Food / tea',
    'Repairs',
    'Electricity',
  ];

  final List<Expense> _expenses = [];
  final List<String> _customNames = [];
  int _lastId = 0;

  Json exportState() => {
    'expenses': [for (final e in _expenses) expenseToJson(e)],
    'names': List<String>.of(_customNames),
    'last': _lastId,
  };

  void importState(Json j) {
    clearAll();
    _expenses.addAll(readList(j['expenses']).map(expenseFromJson));
    _customNames.addAll(readStrings(j['names']));
    _lastId = readInt(j['last']);
  }

  void clearAll() {
    _expenses.clear();
    _customNames.clear();
    _lastId = 0;
  }

  /// Newest first.
  List<Expense> get expenses =>
      List.of(_expenses)..sort((a, b) => b.date.compareTo(a.date));

  /// The "More" part of the name list: the usual ones, then names typed
  /// before.
  List<String> get moreNames => [
    ..._moreNames,
    for (final n in _customNames)
      if (!_isBuiltIn(n)) n,
  ];

  List<String> get allNames => [...usedOftenNames, ...moreNames];

  bool _isBuiltIn(String n) => [
    ...usedOftenNames,
    ..._moreNames,
  ].any((k) => k.toLowerCase() == n.toLowerCase());

  /// Same spelling as a name already in the list, whatever case was typed.
  String _canonical(String typed) {
    for (final n in allNames) {
      if (n.toLowerCase() == typed.toLowerCase()) return n;
    }
    return typed;
  }

  /// Records an expense. A new name is remembered for next time.
  Expense add({
    required String name,
    required double amount,
    String? method,
    DateTime? date,
  }) {
    final typed = name.trim();
    if (typed.isEmpty) throw StateError('Choose or type the expense name.');
    if (amount <= 0) throw StateError('Enter the amount.');
    final clean = _canonical(typed);
    if (!_isBuiltIn(clean) &&
        !_customNames.any((n) => n.toLowerCase() == clean.toLowerCase())) {
      _customNames.add(clean);
    }
    final e = Expense(
      id: 'E${++_lastId}',
      name: clean,
      amount: amount,
      method: method,
      date: date ?? DateTime.now(),
    );
    _expenses.add(e);
    return e;
  }
}
