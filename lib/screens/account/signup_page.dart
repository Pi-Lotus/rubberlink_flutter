import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/storage/app_storage.dart';
import '../../services/account_service.dart';
import '../../services/books_backup.dart';
import '../../services/phone_sign_in.dart';
import '../../widgets/sheet_widgets.dart';
import 'place_picker.dart';

/// Sign-up in 5 steps: phone, code, role, details, place. Signing back in
/// with the number already on this phone skips straight to Home.
class SignupPage extends StatefulWidget {
  const SignupPage({super.key});

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  static const green = SheetStyle.primary;
  static const muted = SheetStyle.labelColor;
  static const red = Color(0xFFB5473A);

  final accounts = AccountService.instance;
  final phone = TextEditingController();
  final code = TextEditingController();
  final name = TextEditingController();
  final extra1 = TextEditingController();
  final extra2 = TextEditingController();

  int step = 0;
  UserRole? role;
  List<String?> place = [null, null, null, null];
  String? error;

  @override
  void dispose() {
    for (final c in [phone, code, name, extra1, extra2]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get dealer => role == UserRole.dealer;

  final signIn = PhoneSignIn.current;

  /// Waiting for Firebase (sending or checking the code, loading).
  bool busy = false;

  Future<void> _next() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      switch (step) {
        case 0:
          // No snackbar here: it would cover the button. The next screen
          // says where the code went.
          final confirmed = await signIn.sendCode(phone.text);
          if (confirmed) {
            await _afterVerified(); // Android read the SMS itself
            return;
          }
        case 1:
          await signIn.verify(code.text);
          await _afterVerified();
          return;
        case 2:
          if (role == null) throw StateError('Pick Grower or Dealer.');
        case 3:
          if (name.text.trim().isEmpty) throw StateError('Enter your name.');
        case 4:
          final a = accounts.create(
            phone: phone.text,
            role: role!,
            name: name.text,
            extra1: extra1.text,
            extra2: extra2.text,
            place: place,
          );
          await signIn.saveAccount(a); // the app switches to Home
          return;
      }
      if (mounted) setState(() => step++);
    } on StateError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Signed in: an account saved for this number goes straight to Home;
  /// a new number carries on with the sign-up steps.
  Future<void> _afterVerified() async {
    final saved = await signIn.loadAccount(phone.text);
    if (saved != null) {
      await _offerRestore(saved.phone);
      accounts.useAccount(saved); // the app switches to Home
      return;
    }
    if (mounted) setState(() => step = 2);
  }

  /// A known number on a phone without its books (new, reset or cleared):
  /// offer to bring them back from the online backup.
  Future<void> _offerRestore(String number) async {
    final backup = BooksBackup.current;
    if (!backup.isOnline || AppStorage.instance.hasBooksFor(number)) return;
    final DateTime at;
    try {
      final found = await backup.findBackup();
      if (found == null) return;
      at = found;
    } catch (_) {
      return; // no internet: carry on, it can be restored later
    }
    if (!mounted) return;
    final restore = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Restore your books?'),
        content: Text(
          'You have a backup from ${formatDate(at)}: Khata, stock, tappers, '
          'cashbook and trips. Bring them to this phone?',
        ),
        actions: [
          TextButton(
            key: const Key('restore-skip'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Start empty'),
          ),
          TextButton(
            key: const Key('restore-yes'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (restore != true) return;
    try {
      final books = await backup.download();
      await AppStorage.instance.putBooks(number, books);
      if (mounted) _snack('Books restored');
    } catch (_) {
      if (mounted) {
        _snack('Couldn’t restore now. Sign out and in again to try later.');
      }
    }
  }

  void _snack(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _resend() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final confirmed = await signIn.sendCode(phone.text);
      if (confirmed) {
        await _afterVerified();
      } else if (mounted) {
        _snack('New code sent');
      }
    } on StateError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        backgroundColor: SheetStyle.background,
        leading: step == 0
            ? null
            : IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back),
                onPressed: busy
                    ? null
                    : () => setState(() {
                        error = null;
                        // After the code is checked, back means start over.
                        step = step == 2 ? 0 : step - 1;
                      }),
              ),
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            for (var i = 0; i < 5; i++)
              Expanded(
                child: Container(
                  height: 4,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: i <= step ? green : const Color(0xFFD5DDD7),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            const SizedBox(width: 8),
            Text(
              'Step ${step + 1} of 5',
              style: const TextStyle(fontSize: 12, color: muted),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: switch (step) {
                  0 => _phoneStep(),
                  1 => _codeStep(),
                  2 => _roleStep(),
                  3 => _detailsStep(),
                  _ => _placeStep(),
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        error!,
                        key: const Key('signup-error'),
                        style: const TextStyle(color: red, fontSize: 13),
                      ),
                    ),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const Key('signup-next'),
                      onPressed: busy ? null : _next,
                      style: FilledButton.styleFrom(
                        backgroundColor: green,
                        minimumSize: const Size(0, 52),
                        shape: const StadiumBorder(),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : Text(switch (step) {
                              0 => 'Send code',
                              1 => 'Verify',
                              4 => 'Finish',
                              _ => 'Next',
                            }),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _title(String t, String sub) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(sub, style: const TextStyle(fontSize: 14, color: muted)),
      ],
    ),
  );

  Widget _hint(String t) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(t, style: const TextStyle(fontSize: 12, color: muted)),
  );

  List<Widget> _phoneStep() => [
    const Padding(
      padding: EdgeInsets.only(bottom: 18),
      child: Row(
        children: [
          Icon(Icons.eco, color: green, size: 28),
          SizedBox(width: 8),
          Text(
            'RubberLink',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: green,
            ),
          ),
        ],
      ),
    ),
    _title(
      'Your phone number',
      'We’ll send a 6-digit code by SMS. No password needed.',
    ),
    SheetTextField(
      key: const Key('signup-phone'),
      label: 'Mobile number (+91)',
      controller: phone,
      hintText: '10-digit number',
      keyboardType: TextInputType.phone,
      autofocus: true,
    ),
    _hint(
      'Used to sign in. Others see it only if you turn on "Show my number".',
    ),
  ];

  List<Widget> _codeStep() => [
    _title('Enter the code', 'Sent to +91 ${phone.text.trim()}'),
    SheetTextField(
      key: const Key('signup-code'),
      label: '6-digit code',
      controller: code,
      hintText: '• • • • • •',
      keyboardType: TextInputType.number,
      autofocus: true,
    ),
    _hint(
      signIn.isDemo
          ? 'Demo: any 6 digits work here. Real SMS codes come on Android.'
          : 'The SMS can take a minute. On some phones the code fills in by itself.',
    ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        onPressed: busy ? null : _resend,
        child: const Text('Resend code'),
      ),
    ),
  ];

  Widget _roleCard(
    UserRole r,
    String title,
    String sub,
    IconData icon,
    Color c,
  ) {
    final on = role == r;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: on ? const Color(0xFFF3FAF5) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: on ? green : const Color(0xFFE5EAE6),
            width: on ? 2 : 1,
          ),
        ),
        child: InkWell(
          key: Key('role-${r.name}'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() {
            if (role != r) {
              extra1.clear();
              extra2.clear();
            }
            role = r;
            error = null;
          }),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: c),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        sub,
                        style: const TextStyle(fontSize: 13, color: muted),
                      ),
                    ],
                  ),
                ),
                if (on) const Icon(Icons.check_circle, color: green),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _roleStep() => [
    _title('I am a…', 'This sets up your home page.'),
    _roleCard(
      UserRole.grower,
      'Grower',
      'I grow and sell rubber',
      Icons.eco_outlined,
      green,
    ),
    _roleCard(
      UserRole.dealer,
      'Dealer',
      'I buy and sell rubber',
      Icons.storefront_outlined,
      const Color(0xFF7A4FA3),
    ),
    _hint('Pick carefully: the role can’t be changed later.'),
  ];

  List<Widget> _detailsStep() {
    final nameField = SheetTextField(
      key: const Key('signup-name'),
      label: 'Your name',
      controller: name,
      hintText: 'Full name',
      textCapitalization: TextCapitalization.words,
    );
    Widget gap() => const SizedBox(height: 10);
    return [
      _title('About you', 'Only your name is needed now.'),
      if (dealer) ...[
        // Dealers: trade licence first.
        SheetTextField(
          key: const Key('signup-extra2'),
          label: 'Trade licence no. (optional)',
          controller: extra2,
          hintText: 'e.g. TL/2026/0451',
          textCapitalization: TextCapitalization.characters,
        ),
        gap(),
        nameField,
        gap(),
        SheetTextField(
          key: const Key('signup-extra1'),
          label: 'Business name (optional)',
          controller: extra1,
          hintText: 'e.g. Ratan Traders',
          textCapitalization: TextCapitalization.words,
        ),
      ] else ...[
        nameField,
        gap(),
        SheetTextField(
          key: const Key('signup-extra1'),
          label: 'Farm / garden name (optional)',
          controller: extra1,
          hintText: 'e.g. Debbarma Rubber Garden',
          textCapitalization: TextCapitalization.words,
        ),
        gap(),
        SheetTextField(
          key: const Key('signup-extra2'),
          label: 'Trees being tapped (optional)',
          controller: extra2,
          hintText: 'e.g. 650',
          keyboardType: TextInputType.number,
        ),
      ],
    ];
  }

  List<Widget> _placeStep() => [
    _title(
      dealer ? 'Where is your shop?' : 'Where is your farm?',
      'Pick from the lists.',
    ),
    PlacePicker(
      place: place,
      onChanged: (p) => setState(() {
        place = p;
        error = null;
      }),
    ),
    _hint('Starting with Tripura and Kerala. More states later.'),
  ];
}
