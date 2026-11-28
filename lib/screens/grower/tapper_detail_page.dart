import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/tapper.dart';
import '../../services/tapper_service.dart';
import '../../widgets/sheet_widgets.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// One tapper's payment record: what was paid this month and in all, every
/// payment (wages, advances, bonuses), and Pay. No amount owed is kept.
class TapperDetailPage extends StatefulWidget {
  final String tapperId;

  const TapperDetailPage({super.key, required this.tapperId});

  @override
  State<TapperDetailPage> createState() => _TapperDetailPageState();
}

class _TapperDetailPageState extends State<TapperDetailPage> {
  static const Color primaryGreen = Color(0xFF1F6B45);
  static const Color mutedText = Color(0xFF5D6A61);

  final service = TapperService.instance;

  Future<void> _pay() async {
    final message = await showRubberSheet<String>(
      context,
      PayTapperSheet(tapperId: widget.tapperId),
    );
    if (!mounted) return;
    setState(() {});
    if (message != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tapper = service.tapperById(widget.tapperId);
    if (tapper == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This tapper no longer exists.')),
      );
    }

    final now = DateTime.now();
    final payments = service.paymentsFor(tapper.id);
    final month = service.paidInMonth(tapper.id, now);
    final all = service.paidInAll(tapper.id);

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: Text(tapper.name),
        backgroundColor: SheetStyle.background,
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: _pay,
              style: FilledButton.styleFrom(
                backgroundColor: primaryGreen,
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Pay'),
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Paid in ${_months[now.month - 1]}',
                  style: const TextStyle(fontSize: 13, color: mutedText),
                ),
                const SizedBox(height: 2),
                Text(
                  formatRupees(month),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: primaryGreen,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatRupees(all)} in all since ${formatShortDate(tapper.addedOn)}',
                  style: const TextStyle(fontSize: 12, color: mutedText),
                ),
              ],
            ),
          ),
          const SheetSection('Payments'),
          if (payments.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text(
                'No payments yet. Tap Pay to record one.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: mutedText),
              ),
            )
          else
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < payments.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 1, color: Color(0xFFE5EAE6)),
                    _paymentRow(payments[i]),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _paymentRow(TapperEntry e) {
    final color = switch (e.kind) {
      TapperEntryKind.advance => const Color(0xFF3478A5),
      TapperEntryKind.bonus => const Color(0xFFB87512),
      _ => primaryGreen,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [e.name, if (e.method != null) e.method!].join(' · '),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  formatDate(e.date),
                  style: const TextStyle(fontSize: 12, color: mutedText),
                ),
              ],
            ),
          ),
          Text(
            formatRupees(e.amount),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Record a payment to the tapper: wages, an advance or a bonus, by Cash or
/// UPI, on a date. Shows the last payment as a reminder. Pops a snackbar
/// message.
class PayTapperSheet extends StatefulWidget {
  final String tapperId;

  const PayTapperSheet({super.key, required this.tapperId});

  @override
  State<PayTapperSheet> createState() => _PayTapperSheetState();
}

class _PayTapperSheetState extends State<PayTapperSheet> {
  final amountController = TextEditingController();
  TapperEntryKind kind = TapperEntryKind.paid;
  String method = TapperService.paymentMethods.first;
  DateTime date = DateTime.now();
  String? error;

  @override
  void dispose() {
    amountController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      helpText: 'Payment date',
    );
    if (picked != null && mounted) setState(() => date = picked);
  }

  void _save() {
    try {
      final entry = TapperService.instance.pay(
        widget.tapperId,
        amount: double.tryParse(amountController.text.trim()) ?? 0,
        method: method,
        kind: kind,
        date: date,
      );
      Navigator.pop(
        context,
        '${entry.name} ${formatRupees(entry.amount)} · $method',
      );
    } on StateError catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = TapperService.instance;
    final tapper = service.tapperById(widget.tapperId)!;
    final last = service.lastPayment(tapper.id);

    return SheetLayout(
      title: 'Pay',
      subtitle:
          '${service.regNoOf(tapper)} · '
          '${last == null ? 'No payments yet' : 'Last paid ${formatRupees(last.amount)} on ${formatShortDate(last.date)}'}',
      error: error,
      buttonLabel: 'Save payment',
      onSave: _save,
      children: [
        const SizedBox(height: 12),
        SheetChoiceChips<TapperEntryKind>(
          pill: true,
          options: TapperService.paymentKinds,
          selected: kind,
          labelOf: (k) => switch (k) {
            TapperEntryKind.advance => 'Advance',
            TapperEntryKind.bonus => 'Bonus',
            _ => 'Wages',
          },
          onSelected: (k) => setState(() => kind = k),
        ),
        const SizedBox(height: 10),
        SheetTextField(
          label: 'Amount',
          controller: amountController,
          hintText: '0',
          suffixText: '₹',
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SheetSection('How'),
        SheetChoiceChips<String>(
          pill: true,
          options: TapperService.paymentMethods,
          selected: method,
          labelOf: (m) => m,
          onSelected: (m) => setState(() => method = m),
        ),
        const SizedBox(height: 10),
        SheetTapField(
          label: 'Date',
          value: formatDate(date),
          icon: Icons.event,
          onTap: _pickDate,
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}
