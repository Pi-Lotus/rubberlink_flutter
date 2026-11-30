import 'package:rubberlink_flutter/services/online_deals.dart';

/// A pretend server: deals kept in memory, and the test plays either side
/// by changing [myUid] and the signed-in account.
class MemoryDeals extends OnlineDeals {
  final Map<String, Map<String, dynamic>> docs = {};
  String? uid;
  int _next = 0;

  @override
  bool get isOnline => true;

  @override
  String? get myUid => uid;

  @override
  List<OnlineDeal> get deals => [
    for (final e in docs.entries)
      if ((e.value['parties'] as List).contains(uid))
        ?OnlineDeal.fromMap(e.key, e.value),
  ];

  @override
  Future<String> create(Map<String, dynamic> data) async {
    final id = 'deal${++_next}abc';
    docs[id] = {...data, 'createdAt': DateTime.now()};
    notifyListeners();
    return id;
  }

  @override
  Future<void> change(
    String id,
    Map<String, dynamic> changes, {
    Map<String, dynamic>? message,
  }) async {
    final d = docs[id]!;
    d.addAll(changes);
    if (message != null) d['messages'] = [...d['messages'] as List, message];
    notifyListeners();
  }

  Future<void> share(String id) => shareMyName(byId(id)!);
}
