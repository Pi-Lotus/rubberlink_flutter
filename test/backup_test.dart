import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/core/storage/app_storage.dart';
import 'package:rubberlink_flutter/main.dart';
import 'package:rubberlink_flutter/services/account_service.dart';
import 'package:rubberlink_flutter/services/books_backup.dart';
import 'package:rubberlink_flutter/services/phone_sign_in.dart';
import 'package:rubberlink_flutter/services/sales_service.dart';
import 'package:rubberlink_flutter/services/tapper_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const jirania = ['Tripura', 'West Tripura', 'Jirania', 'Jirania'];
const bimal = Account(
  phone: '9000000001',
  role: UserRole.grower,
  name: 'Bimal Debbarma',
  place: jirania,
);

/// A backup kept in memory.
class MemoryBackup extends BooksBackup {
  Map<String, String> books = {};
  DateTime? at;
  int downloads = 0;

  @override
  bool get isOnline => true;

  @override
  DateTime? get lastBackup => at;

  @override
  bool get waiting => false;

  @override
  String? get problem => null;

  @override
  void bookSaved(String phone, String book, String raw) => books[book] = raw;

  @override
  Future<void> backUpNow() async {}

  @override
  Future<void> beforeSignOut() async {}

  @override
  Future<DateTime?> findBackup() async => books.isEmpty ? null : at;

  @override
  Future<Map<String, String>> download() async {
    downloads++;
    return Map.of(books);
  }
}

/// Sign-in that knows Bimal's number online (as Firebase would).
class KnownNumberSignIn extends DemoPhoneSignIn {
  @override
  Future<Account?> loadAccount(String phone) async =>
      AccountService.checkPhone(phone) == bimal.phone ? bimal : null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final storage = AppStorage.instance;
  final accounts = AccountService.instance;
  late MemoryBackup backup;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backup = MemoryBackup();
    BooksBackup.current = backup;
    AppStorage.onBookSaved = backup.bookSaved;
    await storage.init();
  });
  tearDown(() async {
    AppStorage.onBookSaved = null;
    BooksBackup.current = NoBooksBackup();
    PhoneSignIn.current = DemoPhoneSignIn();
    await storage.clearAll();
    storage.dispose();
  });

  test('saved books are handed to the backup; the account is not', () async {
    accounts.create(
      phone: bimal.phone,
      role: bimal.role,
      name: bimal.name,
      place: jirania,
    );
    SalesService.instance.recordOutsideSale(
      buyer: 'Ratan Das',
      productType: 'RSS 4',
      kg: 50,
      rate: 190,
    );
    await storage.saveNow();
    expect(backup.books.keys, contains('sales'));
    expect(backup.books.keys, isNot(contains('account')));
    expect(backup.books.keys, isNot(contains('settings')));
    expect(backup.books['sales'], contains('Ratan Das'));
    expect(storage.hasBooksFor(bimal.phone), isTrue);
    expect(storage.hasBooksFor('9000000002'), isFalse);
    expect(storage.currentBooks().keys, containsAll(['sales', 'stock']));
  });

  test('restored books load when the number signs in', () async {
    accounts.create(
      phone: bimal.phone,
      role: bimal.role,
      name: bimal.name,
      place: jirania,
    );
    TapperService.instance.addTapper(name: 'Sanjay');
    await storage.saveNow();
    final saved = Map.of(backup.books);

    // The phone is cleared: nothing left on it.
    await storage.clearAll();
    expect(storage.hasBooksFor(bimal.phone), isFalse);
    expect(TapperService.instance.tappers, isEmpty);

    await storage.putBooks(bimal.phone, {...saved, 'nonsense': 'x'});
    accounts.useAccount(bimal);
    expect(TapperService.instance.tappers.single.name, 'Sanjay');
  });

  test('the Account line', () {
    final now = DateTime.now();
    expect(NoBooksBackup().statusLine, 'Only on this phone');
    expect(backup.statusLine, 'Not backed up yet');
    backup.at = DateTime(now.year, now.month, now.day, 9, 5);
    expect(backup.statusLine, 'Backed up today 09:05');
  });

  testWidgets('signing in on an empty phone offers to restore', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    // Bimal's books from his old phone.
    accounts.create(
      phone: bimal.phone,
      role: bimal.role,
      name: bimal.name,
      place: jirania,
    );
    TapperService.instance.addTapper(name: 'Sanjay');
    await tester.runAsync(storage.saveNow);
    backup.at = DateTime(2026, 11, 28);
    await tester.runAsync(storage.clearAll); // a new phone
    PhoneSignIn.current = KnownNumberSignIn();

    await tester.pumpWidget(const RubberLinkApp());
    Future<void> type(String key, String text) => tester.enterText(
      find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byType(TextField),
      ),
      text,
    );
    await type('signup-phone', bimal.phone);
    await tester.tap(find.byKey(const Key('signup-next')));
    await tester.pumpAndSettle();
    await type('signup-code', '123456');
    await tester.tap(find.byKey(const Key('signup-next')));
    // The button's spinner turns behind the dialog: pump, don't settle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Restore your books?'), findsOneWidget);
    expect(find.textContaining('28 Nov 2026'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('restore-yes')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(backup.downloads, 1);
    expect(find.text('Welcome, Bimal!'), findsOneWidget);
    expect(TapperService.instance.tappers.single.name, 'Sanjay');
  });
}
