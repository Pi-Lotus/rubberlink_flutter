import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'core/storage/app_storage.dart';
import 'firebase_options.dart';
import 'screens/account/signup_page.dart';
import 'screens/dealer/dealer_home_page.dart';
import 'screens/grower/grower_home_page.dart';
import 'services/account_service.dart';
import 'services/books_backup.dart';
import 'services/online_deals.dart';
import 'services/online_listings.dart';
import 'services/online_wanted.dart';
import 'services/phone_sign_in.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await startFirebase();
  // Load what was saved on this device before Home appears.
  await AppStorage.instance.init();
  runApp(const RubberLinkApp());
}

/// True once Firebase (project rubberlink-app) has started on this device.
/// Then sign-in uses real SMS codes and the account is saved online.
bool firebaseReady = false;

/// Starts Firebase where it's set up (Android for now). If it can't start
/// (no settings for this device, or an error), sign-in stays the demo and
/// everything stays on the phone, as before.
Future<void> startFirebase() async {
  final options = DefaultFirebaseOptions.currentPlatform;
  if (options == null) return;
  try {
    await Firebase.initializeApp(options: options);
    firebaseReady = true;
    final online = FirebasePhoneSignIn();
    PhoneSignIn.current = online;
    // Account changes (place, show number, role) are saved online too.
    AccountService.onChanged = online.saveAccount;
    // Offers and deals with real people, live.
    OnlineDeals.current = FirebaseOnlineDeals();
    // Market listings: mine go online, others' show to buyers live.
    OnlineListings.current = FirebaseOnlineListings();
    // Dealers' wanted posts, live.
    OnlineWanted.current = FirebaseOnlineWanted();
    // A private online copy of the books, saved as they change.
    final backup = FirebaseBooksBackup();
    BooksBackup.current = backup;
    AppStorage.onBookSaved = backup.bookSaved;
  } catch (e) {
    debugPrint('Firebase did not start: $e');
  }
}

class RubberLinkApp extends StatelessWidget {
  const RubberLinkApp({super.key});

  static const Color primaryGreen = Color(0xFF1F6B45);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'RubberLink',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: primaryGreen),
        scaffoldBackgroundColor: const Color(0xFFF3F6F3),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF1D2420),
          elevation: 0,
          surfaceTintColor: Colors.transparent,
        ),
      ),
      home: const AppGate(),
    );
  }
}

/// Sign-up until there's a signed-in account, then the home page for its
/// role: growers get the grower home, dealers the dealer home.
class AppGate extends StatelessWidget {
  const AppGate({super.key});

  @override
  Widget build(BuildContext context) {
    final accounts = AccountService.instance;
    return ListenableBuilder(
      listenable: accounts,
      builder: (context, _) {
        final a = accounts.account;
        if (!accounts.signedIn || a == null) return const SignupPage();
        // A new key per role, so switching role starts a fresh home.
        return a.isGrower
            ? const GrowerHomePage(key: ValueKey('grower'))
            : const DealerHomePage(key: ValueKey('dealer'));
      },
    );
  }
}
