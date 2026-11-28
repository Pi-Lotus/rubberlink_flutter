import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/sale.dart';
import '../../services/sale_slip_pdf.dart';
import '../../services/sales_service.dart';
import '../../widgets/sheet_widgets.dart';
import '../../widgets/slip_pdf_button.dart';

/// One sale as a slip: every detail, money received, and + Got money.
class SaleSlipPage extends StatefulWidget {
  final String saleId;

  const SaleSlipPage({super.key, required this.saleId});

  @override
  State<SaleSlipPage> createState() => _SaleSlipPageState();
}

class _SaleSlipPageState extends State<SaleSlipPage> {
  static const Color green = Color(0xFF1F6B45);
  static const Color red = Color(0xFFB5473A);
  static const Color orange = Color(0xFFB87512);
  static const Color mutedText = Color(0xFF6B756F);

  Future<void> _gotMoney(Sale sale) async {
    final saved = await showRubberSheet<Sale>(
      context,
      GotMoneySheet(saleId: sale.id),
    );
    if (!mounted) return;
    setState(() {});
    if (saved != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved.isPaid
                ? 'Saved · sale fully paid'
                : 'Saved · ${formatRupees(saved.due)} still due',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sale = SalesService.instance.saleById(widget.saleId);
    if (sale == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This sale no longer exists.')),
      );
    }
    final now = DateTime.now();
    final late = sale.isOverdue(now);
    final status = sale.isPaid
        ? 'Fully paid'
        : late
        ? 'Overdue since ${formatShortDate(sale.dueDate)}'
        : 'Due ${formatDate(sale.dueDate)}';
    final statusColor = sale.isPaid
        ? green
        : late
        ? red
        : orange;

    final lines = <(String, String, Color?, bool)>[
      ('Buyer', sale.buyer, null, false),
      ('Listing', sale.listingNumber ?? 'Sold outside the app', null, false),
      ('Product type', sale.productType, null, false),
      ('Weighed', formatKg(sale.kg), null, false),
      for (final d in sale.deductions.where((d) => d.isKg))
        (d.reason, '−${formatKg(d.amount)}', red, false),
      if (sale.kgCut > 0) ('Paid weight', formatKg(sale.paidKg), null, false),
      ('Price', '₹${_plain(sale.rate)} /kg', null, false),
      ('Gross', formatRupees(sale.gross), null, false),
      for (final d in sale.deductions.where((d) => !d.isKg))
        (d.reason, '−${formatRupees(d.amount)}', red, false),
      ('Net amount', formatRupees(sale.net), null, true),
      ('Received', formatRupees(sale.received), green, false),
      (
        'Balance due',
        sale.isPaid ? 'Nil' : formatRupees(sale.due),
        statusColor,
        true,
      ),
    ];

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: Text('Sale ${sale.saleNumber}'),
        backgroundColor: SheetStyle.background,
        actions: [
          SlipPdfButton(
            fileName: 'RubberLink-${sale.saleNumber}',
            build: () => buildSaleSlipPdf(sale),
          ),
        ],
      ),
      bottomNavigationBar: sale.isPaid
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                child: SizedBox(
                  height: 50,
                  child: FilledButton(
                    onPressed: () => _gotMoney(sale),
                    style: FilledButton.styleFrom(
                      backgroundColor: green,
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('+ Got money'),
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
                        'Sale slip',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      formatDate(sale.date),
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
          if (sale.payments.isNotEmpty) ...[
            const SheetSection('Money received'),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE5EAE6)),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < sale.payments.length; i++)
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
                              '${formatDate(sale.payments[i].date)} · ${sale.payments[i].method}',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                          Text(
                            formatRupees(sale.payments[i].amount),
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

  String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}

/// Money received later for a sale. Returns the updated sale.
class GotMoneySheet extends StatefulWidget {
  final String saleId;

  const GotMoneySheet({super.key, required this.saleId});

  @override
  State<GotMoneySheet> createState() => _GotMoneySheetState();
}

class _GotMoneySheetState extends State<GotMoneySheet> {
  late final TextEditingController amountController;
  String method = SalesService.paymentMethods.first;
  DateTime date = DateTime.now();
  String? error;

  /// Pick the day the money came: from the sale day up to today.
  Future<void> _pickDate() async {
    final sale = SalesService.instance.saleById(widget.saleId)!;
    final now = DateTime.now();
    final first = DateTime(sale.date.year, sale.date.month, sale.date.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: date.isBefore(first) ? first : date,
      firstDate: first,
      lastDate: now,
      helpText: 'Money received on',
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
    final sale = SalesService.instance.saleById(widget.saleId)!;
    amountController = TextEditingController(text: sale.due.round().toString());
    amountController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    amountController.dispose();
    super.dispose();
  }

  void _save() {
    try {
      final updated = SalesService.instance.addPayment(
        widget.saleId,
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
    final sale = SalesService.instance.saleById(widget.saleId)!;
    final after =
        sale.due - (double.tryParse(amountController.text.trim()) ?? 0);
    return SheetLayout(
      title: 'Got money',
      subtitle: '${sale.saleNumber} · ${formatRupees(sale.due)} due',
      error: error,
      buttonLabel: 'Save',
      onSave: _save,
      aboveButton: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          after > 0.5
              ? 'Still due after this: ${formatRupees(after)}'
              : 'This settles the sale',
          style: const TextStyle(fontSize: 13, color: SheetStyle.labelColor),
        ),
      ),
      children: [
        const SizedBox(height: 12),
        SheetTextField(
          label: 'Amount received',
          controller: amountController,
          hintText: '0',
          suffixText: '₹',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SheetSection('How'),
        SheetChoiceChips<String>(
          options: SalesService.paymentMethods,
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
