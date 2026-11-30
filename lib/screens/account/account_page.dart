import 'package:flutter/material.dart';

import '../../core/storage/app_storage.dart';
import '../../services/account_service.dart';
import '../../services/phone_sign_in.dart';
import '../../widgets/sheet_widgets.dart';
import 'place_picker.dart';

/// The Account tab: profile, place, privacy, role, sign out and the danger
/// zone. No Scaffold: it sits inside a home page.
class AccountView extends StatefulWidget {
  const AccountView({super.key});

  @override
  State<AccountView> createState() => _AccountViewState();
}

class _AccountViewState extends State<AccountView> {
  static const green = SheetStyle.primary;
  static const purple = Color(0xFF7A4FA3);
  static const red = Color(0xFFB5473A);
  static const muted = SheetStyle.labelColor;
  static const line = Color(0xFFE5EAE6);

  final accounts = AccountService.instance;

  void _snack(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  @override
  Widget build(BuildContext context) {
    final a = accounts.account;
    if (a == null) return const SizedBox.shrink();
    final roleColor = a.isGrower ? green : purple;
    final roleBg = a.isGrower
        ? const Color(0xFFDDEDE3)
        : const Color(0xFFEFE8F6);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 32),
      children: [
        Center(
          child: CircleAvatar(
            radius: 34,
            backgroundColor: roleBg,
            child: Text(
              a.initials,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: roleColor,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          a.name,
          key: const Key('account-name'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(
                color: roleBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                a.isGrower ? 'Grower' : 'Dealer',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: roleColor,
                ),
              ),
            ),
            Flexible(
              child: Text(
                ' · ${a.placeShort}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: muted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _box([
          _row('Phone', '+91 ${a.phoneShown}'),
          _row(
            'Place',
            '${a.village}, ${a.place[2]}',
            key: const Key('account-place'),
            onTap: _editPlace,
          ),
          if (a.extra1.isNotEmpty)
            _row(a.isGrower ? 'Farm' : 'Business', a.extra1),
          if (a.extra2.isNotEmpty)
            _row(a.isGrower ? 'Trees tapped' : 'Trade licence', a.extra2),
          _row('Market record', 'New on RubberLink'),
        ]),
        const SizedBox(height: 10),
        _box([
          SwitchListTile(
            key: const Key('account-show-number'),
            contentPadding: EdgeInsets.zero,
            activeThumbColor: Colors.white,
            activeTrackColor: green,
            title: Text(
              a.isGrower
                  ? 'Show my number to buyers'
                  : 'Show my number to growers',
              style: const TextStyle(fontSize: 14),
            ),
            subtitle: Text(
              a.showNumber
                  ? 'They can call you from a listing'
                  : 'They see it only after a deal is made',
              style: const TextStyle(fontSize: 12, color: muted),
            ),
            value: a.showNumber,
            onChanged: (v) => setState(() => accounts.setShowNumber(v)),
          ),
          () {
            final locked = !AccountService.freeRoleSwitch && a.roleChanged;
            return _row(
              'Role',
              locked
                  ? '${a.isGrower ? 'Grower' : 'Dealer'} · changed once'
                  : 'Switch to ${a.isGrower ? 'Dealer' : 'Grower'}',
              key: const Key('account-role'),
              valueColor: locked ? muted : green,
              onTap: locked ? null : _switchRole,
            );
          }(),
        ]),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          key: const Key('account-sign-out'),
          onPressed: _signOut,
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
          style: OutlinedButton.styleFrom(
            foregroundColor: green,
            side: const BorderSide(color: Color(0xFFCFE0D5), width: 1.5),
            minimumSize: const Size(0, 48),
            shape: const StadiumBorder(),
          ),
        ),
        const SizedBox(height: 26),
        const Text(
          'Danger zone',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: red,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _confirmClearAll,
          icon: const Icon(Icons.delete_outline),
          label: const Text('Clear all data'),
          style: OutlinedButton.styleFrom(
            foregroundColor: red,
            side: const BorderSide(color: Color(0xFFE9C3BD)),
            minimumSize: const Size(0, 48),
            shape: const StadiumBorder(),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'For testing: removes everything saved on this phone, your account '
          'too.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: muted),
        ),
      ],
    );
  }

  // A Material (not a coloured box), so the switch row's tap ripple shows.
  Widget _box(List<Widget> children) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: line),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: Color(0xFFF0F3F1)),
            children[i],
          ],
        ],
      ),
    ),
  );

  Widget _row(
    String k,
    String v, {
    Key? key,
    Color? valueColor,
    VoidCallback? onTap,
  }) => InkWell(
    key: key,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Text(k, style: const TextStyle(fontSize: 14, color: muted)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              v,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: valueColor,
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, size: 20, color: muted),
          ],
        ],
      ),
    ),
  );

  Future<void> _editPlace() async {
    final a = accounts.account!;
    final saved = await showRubberSheet<bool>(
      context,
      _PlaceSheet(initial: List<String?>.of(a.place)),
    );
    if (saved == true && mounted) {
      setState(() {});
      _snack('Place saved');
    }
  }

  Future<void> _switchRole() async {
    final a = accounts.account!;
    final to = a.isGrower ? 'Dealer' : 'Grower';
    if (AccountService.freeRoleSwitch) {
      // For now: switch straight away, as often as you like.
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Switched to the $to home')));
      accounts.switchRole();
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Switch to $to?'),
        content: Text(
          'You can change your role only once. Your home page changes to the '
          '$to home. Your farm or business details are cleared; your stock, '
          'Khata and other records stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep my role'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Switch to $to'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    accounts.switchRole(); // the app switches home page
  }

  Future<void> _signOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Your records stay on this phone. Sign in again with the same number '
          'to get back to them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay signed in'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await PhoneSignIn.current.signOut(); // ends the online session too
    accounts.signOut();
  }

  /// Asks first, then wipes everything, the account too.
  Future<void> _confirmClearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear all data?'),
        content: const Text(
          'This deletes all your stock, listings, sales, purchases, tappers, '
          'wages, market deals and Express trips saved on this phone, and '
          'signs you out. It can’t be undone. Your account (name, role, '
          'place) stays online: sign in with the same number to get it back.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep my data'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: red),
            child: const Text('Clear everything'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await PhoneSignIn.current.signOut();
    await AppStorage.instance.clearAll(); // back to sign-up
  }
}

/// Change the place from Account.
class _PlaceSheet extends StatefulWidget {
  final List<String?> initial;

  const _PlaceSheet({required this.initial});

  @override
  State<_PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends State<_PlaceSheet> {
  late List<String?> place = widget.initial;
  String? error;

  @override
  Widget build(BuildContext context) => SheetLayout(
    title: 'Your place',
    subtitle: 'Pick from the lists.',
    error: error,
    buttonLabel: 'Save place',
    onSave: () {
      try {
        AccountService.instance.setPlace(place);
        Navigator.pop(context, true);
      } on StateError catch (e) {
        setState(() => error = e.message);
      }
    },
    children: [
      PlacePicker(
        place: place,
        onChanged: (p) => setState(() {
          place = p;
          error = null;
        }),
      ),
    ],
  );
}
