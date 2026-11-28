import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/core/storage/codecs.dart';
import 'package:rubberlink_flutter/services/tapper_service.dart';

void main() {
  final service = TapperService.instance;

  test('register numbers count up and are never reused', () {
    final a = service.addTapper(name: 'Reg One');
    final b = service.addTapper(name: 'Reg Two');
    expect(a.regNo, isNotEmpty);
    final na = int.parse(a.regNo.replaceAll(RegExp(r'\D'), ''));
    final nb = int.parse(b.regNo.replaceAll(RegExp(r'\D'), ''));
    expect(nb, na + 1);
  });

  test('missing details are listed, and clear once filled', () {
    final t = service.addTapper(name: 'Needs Details');
    expect(t.missing, containsAll(['No ID', 'No emergency no.', 'No phone']));
    final done = service.updateTapper(
      t.copyWith(
        phone: () => '9800000000',
        village: () => 'Mohanpur',
        idType: () => 'Aadhaar',
        idNumber: () => '1234 5678 4821',
        emergency: () => 'Rina · 9700000000',
        idProofPath: () => 'id_proof/t1.jpg',
      ),
    );
    expect(done.missing, isEmpty);
    expect(done.idMasked, 'Aadhaar ••••4821');
  });

  test('a tapper who leaves stays in the register and can come back', () {
    final t = service.addTapper(name: 'Leaving Soon');
    service.markLeft(t.id, on: DateTime(2026, 9, 30), reason: 'Moved to town');
    expect(service.working.any((x) => x.id == t.id), isFalse);
    final gone = service.leftTappers.firstWhere((x) => x.id == t.id);
    expect(gone.leftReason, 'Moved to town');
    service.rejoin(t.id);
    expect(service.working.any((x) => x.id == t.id), isTrue);
  });

  test('register details survive saving', () {
    final t = service.updateTapper(
      service
          .addTapper(name: 'Saved Record')
          .copyWith(
            guardian: () => 'Ratan',
            birthDate: () => DateTime(1992, 2, 14),
            block: () => 'Block A',
            trees: () => 450,
            idProofPath: () => '/docs/id_proofs/id_1.pdf',
          ),
    );
    final back = tapperFromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(tapperToJson(t))) as Map),
    );
    expect(back.regNo, t.regNo);
    expect(back.guardian, 'Ratan');
    expect(back.birthDate, DateTime(1992, 2, 14));
    expect(back.trees, 450);
    expect(back.idProofPath, '/docs/id_proofs/id_1.pdf');
    expect(back.isActive, isTrue);
  });
}
