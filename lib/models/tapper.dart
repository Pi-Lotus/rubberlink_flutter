/// A tapper's entry in the farm's tapper register: who they are, how to
/// reach them, where they work and their ID proof. Wages are kept
/// separately as [TapperEntry] lines.
class Tapper {
  final String id;

  /// Register number shown to people, e.g. TAP-0001.
  final String regNo;
  final String name;
  final String? phone;

  /// Date they joined the farm.
  final DateTime addedOn;

  // Identity
  final String? guardian; // father / husband
  final DateTime? birthDate;
  final String? village;
  final String? address;
  final String? idType; // Aadhaar or Voter ID
  final String? idNumber; // kept on the phone; shown masked
  final String? emergency; // name and number

  // Work
  final String? block;
  final int? trees;

  /// Photo or PDF of the ID, copied into the app's own storage.
  final String? idProofPath;

  // Leaving
  final DateTime? leftOn;
  final String? leftReason;

  const Tapper({
    required this.id,
    this.regNo = '',
    required this.name,
    this.phone,
    required this.addedOn,
    this.guardian,
    this.birthDate,
    this.village,
    this.address,
    this.idType,
    this.idNumber,
    this.emergency,
    this.block,
    this.trees,
    this.idProofPath,
    this.leftOn,
    this.leftReason,
  });

  bool get isActive => leftOn == null;

  /// "Aadhaar ••••4821": never the whole number on screen.
  String? get idMasked {
    final n = idNumber?.replaceAll(RegExp(r'\s'), '') ?? '';
    if (n.isEmpty) return null;
    final last = n.length <= 4 ? n : n.substring(n.length - 4);
    return '${idType ?? 'ID'} ••••$last';
  }

  /// What's still missing from the record, in plain words.
  List<String> get missing => [
    if ((idNumber ?? '').trim().isEmpty) 'No ID',
    if ((idProofPath ?? '').isEmpty) 'No ID proof',
    if ((emergency ?? '').trim().isEmpty) 'No emergency no.',
    if ((phone ?? '').trim().isEmpty) 'No phone',
    if ((village ?? '').trim().isEmpty && (address ?? '').trim().isEmpty)
      'No address',
  ];

  Tapper copyWith({
    String? regNo,
    String? name,
    String? Function()? phone,
    DateTime? addedOn,
    String? Function()? guardian,
    DateTime? Function()? birthDate,
    String? Function()? village,
    String? Function()? address,
    String? Function()? idType,
    String? Function()? idNumber,
    String? Function()? emergency,
    String? Function()? block,
    int? Function()? trees,
    String? Function()? idProofPath,
    DateTime? Function()? leftOn,
    String? Function()? leftReason,
  }) => Tapper(
    id: id,
    regNo: regNo ?? this.regNo,
    name: name ?? this.name,
    phone: phone != null ? phone() : this.phone,
    addedOn: addedOn ?? this.addedOn,
    guardian: guardian != null ? guardian() : this.guardian,
    birthDate: birthDate != null ? birthDate() : this.birthDate,
    village: village != null ? village() : this.village,
    address: address != null ? address() : this.address,
    idType: idType != null ? idType() : this.idType,
    idNumber: idNumber != null ? idNumber() : this.idNumber,
    emergency: emergency != null ? emergency() : this.emergency,
    block: block != null ? block() : this.block,
    trees: trees != null ? trees() : this.trees,
    idProofPath: idProofPath != null ? idProofPath() : this.idProofPath,
    leftOn: leftOn != null ? leftOn() : this.leftOn,
    leftReason: leftReason != null ? leftReason() : this.leftReason,
  );
}

/// paid: wages paid. advance: money given ahead. bonus: extra money.
/// These three are the tapper's payment record.
/// wages: wages that became due, from before payments-only; kept in saved
/// data but no longer shown or counted.
enum TapperEntryKind { wages, paid, advance, bonus }

/// One line in a tapper's payment record.
class TapperEntry {
  final String id;
  final String tapperId;
  final TapperEntryKind kind;
  final double amount;
  final DateTime date;

  /// Wages only, optional: how many days the amount is for.
  final int? days;

  /// Payments: Cash or UPI (older ones may say Bank transfer).
  final String? method;
  final String? note;

  const TapperEntry({
    required this.id,
    required this.tapperId,
    required this.kind,
    required this.amount,
    required this.date,
    this.days,
    this.method,
    this.note,
  });

  /// A payment, as opposed to an old "wages due" line.
  bool get isPayment => kind != TapperEntryKind.wages;

  /// "Wages", "Advance" or "Bonus" for payments; "Wages due" for old lines.
  String get name => switch (kind) {
    TapperEntryKind.wages => 'Wages due',
    TapperEntryKind.paid => 'Wages',
    TapperEntryKind.advance => 'Advance',
    TapperEntryKind.bonus => 'Bonus',
  };

  /// "7 days", or null when no days were given.
  String? get basis =>
      days == null ? null : '$days ${days == 1 ? 'day' : 'days'}';
}
