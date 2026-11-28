import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/purchase.dart';
import '../../services/grower_inventory_service.dart';
import '../../services/purchase_service.dart';
import '../../services/sale_slip_pdf.dart';
import '../../widgets/sheet_widgets.dart';
import '../../widgets/slip_pdf_button.dart';
import 'stock_detail_page.dart';

/// One purchase: details, money paid, its lot, Pay and Delete.
class PurchaseSlipPage extends StatefulWidget {
  final String purchaseId;

  const PurchaseSlipPage({super.key, required this.purchaseId});

  @override
  State<PurchaseSlipPage> createState() => _PurchaseSlipPageState();
}

class _PurchaseSlipPageState extends State<PurchaseSlipPage> {
  static const Color green = Color(0xFF1F6B45);
  static const Color red = Color(0xFFB5473A);
  static const Color orange = Color(0xFFB87512);
  static const Color mutedText = Color(0xFF6B756F);

  final service = PurchaseService.instance;

  Future<void> _pay(Purchase p) async {
    final saved = await showRubberSheet<Purchase>(
      context,
      PayPurchaseSheet(purchaseId: p.id),
    );
    if (!mounted) return;
    setState(() {});
    if (saved != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved.isPaid
                ? 'Paid · nothing owed to ${saved.seller}'
                : 'Paid · you still owe ${formatRupees(saved.owed)}',
          ),
        ),
      );
    }
  }

  Future<void> _delete(Purchase p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete ${p.purchaseNumber}?'),
        content: Text(
          p.lotNumber == null
              ? 'This purchase will be removed from the Khata.'
              : 'This purchase and ${p.lotNumber} in My Stock will be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      service.deletePurchase(p.id);
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(content: Text('${p.purchaseNumber} deleted')),
      );
    } on StateError catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = service.purchaseById(widget.purchaseId);
    if (p == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This purchase no longer exists.')),
      );
    }
    final late = p.isOverdue(DateTime.now());
    final status = p.isPaid
        ? 'Fully paid'
        : late
        ? 'You owe ${formatRupees(p.owed)} · late since ${formatShortDate(p.dueDate)}'
        : 'You owe ${formatRupees(p.owed)} · due ${formatShortDate(p.dueDate)}';
    final statusColor = p.isPaid
        ? green
        : late
        ? red
        : orange;
    final lotExists =
        p.stockId != null &&
        GrowerInventoryService.instance.stockById(p.stockId!) != null;

    final lines = <(String, String, Color?, bool)>[
      ('Seller', p.seller, null, false),
      ('Product type', p.productType, null, false),
      ('Weighed', formatKg(p.kg), null, false),
      for (final d in p.deductions.where((d) => d.isKg))
        (d.reason, '−${formatKg(d.amount)}', red, false),
      if (p.kgCut > 0) ('Paid weight', formatKg(p.paidKg), null, false),
      (
        'Price',
        '₹${p.rate == p.rate.roundToDouble() ? p.rate.toStringAsFixed(0) : p.rate.toStringAsFixed(2)} /kg',
        null,
        false,
      ),
      if (p.deductions.isNotEmpty)
        ('Gross', formatRupees(p.gross), null, false),
      for (final d in p.deductions.where((d) => !d.isKg))
        (d.reason, '−${formatRupees(d.amount)}', red, false),
      ('Amount', formatRupees(p.amount), null, true),
      ('Paid', formatRupees(p.paid), green, false),
      ('You owe', p.isPaid ? 'Nil' : formatRupees(p.owed), statusColor, true),
    ];

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: Text('Purchase ${p.purchaseNumber}'),
        backgroundColor: SheetStyle.background,
        actions: [
          SlipPdfButton(
            fileName: 'RubberLink-${p.purchaseNumber}',
            build: () => buildPurchaseSlipPdf(p),
          ),
          IconButton(
            tooltip: 'Delete purchase',
            onPressed: () => _delete(p),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      bottomNavigationBar: p.isPaid
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                child: SizedBox(
                  height: 50,
                  child: FilledButton(
                    onPressed: () => _pay(p),
                    style: FilledButton.styleFrom(
                      backgroundColor: green,
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text('Pay ${formatRupees(p.owed)}'),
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
              border: Border.all(color: const Color(0xFFE5EAE6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Purchase slip',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      formatDate(p.date),
                      style: const TextStyle(fontSize: 12, color: mutedText),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  status,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
                const SizedBox(height: 8),
                for (final l in lines)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: Color(0xFFF0F3F1))),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.$1,
                            style: TextStyle(
                              fontSize: l.$4 ? 14 : 13,
                              fontWeight: l.$4
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                              color: l.$4 ? null : mutedText,
                            ),
                          ),
                        ),
                        Text(
                          l.$2,
                          style: TextStyle(
                            fontSize: l.$4 ? 15 : 13,
                            fontWeight: l.$4
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: l.$3,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (p.lotNumber != null) ...[
            const SizedBox(height: 10),
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(
                  Icons.inventory_2_outlined,
                  color: Color(0xFF3478A5),
                ),
                title: Text('Added to My Stock as ${p.lotNumber}'),
                subtitle: Text(
                  lotExists ? 'Tap to open the lot' : 'This lot was removed',
                ),
                trailing: lotExists ? const Icon(Icons.chevron_right) : null,
                onTap: lotExists
                    ? () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                StockDetailPage(stockId: p.stockId!),
                          ),
                        );
                        if (mounted) setState(() {});
                      }
                    : null,
              ),
            ),
          ],
          if (p.payments.isNotEmpty) ...[
            const SheetSection('Money paid'),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE5EAE6)),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < p.payments.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        border: i == 0
                            ? null
                            : const Border(
                                top: BorderSide(color: Color(0xFFF0F3F1)),
                              ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${formatDate(p.payments[i].date)} · ${p.payments[i].method}',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                          Text(
                            formatRupees(p.payments[i].amount),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: green,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Money paid to the seller later. Returns the updated purchase.
class PayPurchaseSheet extends StatefulWidget {
  final String purchaseId;

  const PayPurchaseSheet({super.key, required this.purchaseId});

  @override
  State<PayPurchaseSheet> createState() => _PayPurchaseSheetState();
}

class _PayPurchaseSheetState extends State<PayPurchaseSheet> {
  late final TextEditingController amountController;
  String method = PurchaseService.paymentMethods.first;
  DateTime date = DateTime.now();
  String? error;

  /// Pick the day you paid: from the purchase day up to today.
  Future<void> _pickDate() async {
    final p = PurchaseService.instance.purchaseById(widget.purchaseId)!;
    final now = DateTime.now();
    final first = DateTime(p.date.year, p.date.month, p.date.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: date.isBefore(first) ? first : date,
      firstDate: first,
      lastDate: now,
      helpText: 'Paid on',
    );
    if (picked != null && mounted) setState(() => date = picked);
  }

  /// The picked day at the current time; now when it's today.
  DateTime get _when {
    final now = DateTime.now();
    final today =
        date.year == now.year && date.month == now.month && date.day == now.day;
    return today
        ? now
        : DateTime(date.year, date.month, date.day, now.hour, now.minute);
  }

  @override
  void initState() {
    super.initState();
    final p = PurchaseService.instance.purchaseById(widget.purchaseId)!;
    amountController = TextEditingController(text: p.owed.round().toString());
    amountController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    amountController.dispose();
    super.dispose();
  }

  void _save() {
    try {
      final updated = PurchaseService.instance.pay(
        widget.purchaseId,
        amount: double.tryParse(amountController.text.trim()) ?? 0,
        method: method,
        date: _when,
      );
      Navigator.pop(context, updated);
    } on StateError catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PurchaseService.instance.purchaseById(widget.purchaseId)!;
    final after = p.owed - (double.tryParse(amountController.text.trim()) ?? 0);
    return SheetLayout(
      title: 'Pay',
      subtitle: '${p.purchaseNumber} · you owe ${formatRupees(p.owed)}',
      error: error,
      buttonLabel: 'Save payment',
      onSave: _save,
      aboveButton: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          after > 0.5
              ? 'Still owed after this: ${formatRupees(after)}'
              : 'This settles the purchase',
          style: const TextStyle(fontSize: 13, color: SheetStyle.labelColor),
        ),
      ),
      children: [
        const SizedBox(height: 12),
        SheetTextField(
          label: 'Amount paid',
          controller: amountController,
          hintText: '0',
          suffixText: '₹',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SheetSection('How'),
        SheetChoiceChips<String>(
          options: PurchaseService.paymentMethods,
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
      ],
    );
  }
}
