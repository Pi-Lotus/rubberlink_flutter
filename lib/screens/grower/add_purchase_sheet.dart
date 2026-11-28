import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/formatters.dart';
import '../../models/purchase.dart';
import '../../models/sale.dart';
import '../../models/stock_entry.dart';
import '../../services/grower_inventory_service.dart';
import '../../services/purchase_service.dart';
import '../../services/sale_slip_pdf.dart';
import '../../widgets/sheet_widgets.dart';
import 'record_sale_sheet.dart' show DeductionSheet;

enum _PaidNow { all, part, later }

/// Records rubber bought from someone else, in three steps like Record
/// sale: rubber (with deductions and Add to My Stock), payment and due
/// date, then a bill to check. Returns the new purchase.
Future<Purchase?> showAddPurchaseSheet(BuildContext context) {
  return showRubberSheet<Purchase>(context, const AddPurchaseSheet());
}

class AddPurchaseSheet extends StatefulWidget {
  const AddPurchaseSheet({super.key});

  @override
  State<AddPurchaseSheet> createState() => _AddPurchaseSheetState();
}

class _AddPurchaseSheetState extends State<AddPurchaseSheet> {
  static const green = Color(0xFF1F6B45);
  static const orange = Color(0xFFB87512);
  static const red = Color(0xFFB5473A);
  static const blue = Color(0xFF185FA5);
  static const ink = Color(0xFF1D2420);
  static const line = Color(0xFFE5EAE6);

  /// Due date choices: days after the purchase, or a picked day (-1).
  static const _dueChoices = [0, 7, 15, 30, -1];

  final service = PurchaseService.instance;
  final newSellerController = TextEditingController();
  final kgController = TextEditingController();
  final rateController = TextEditingController();
  final paidController = TextEditingController();

  int step = 0;
  DateTime date = DateTime.now();
  String? seller;
  bool newSeller = false;
  String productType = StockProducts.all[1];

  /// Which drop-down list is open: 'seller', 'product' or null.
  String? openList;
  final List<SaleDeduction> deductions = [];
  bool addToStock = true;
  _PaidNow paid = _PaidNow.all;
  String method = PurchaseService.paymentMethods.first;
  int dueChoice = 0;
  DateTime? pickedDue;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    if (service.sellers.isEmpty) {
      newSeller = true;
    } else {
      seller = service.sellers.last;
    }
    for (final c in [kgController, rateController, paidController]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    newSellerController.dispose();
    kgController.dispose();
    rateController.dispose();
    paidController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Numbers

  String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  double _num(TextEditingController c) => double.tryParse(c.text.trim()) ?? 0;

  String get _sellerName =>
      newSeller ? newSellerController.text.trim() : (seller ?? '');

  /// The purchase as it stands, for the totals and the bill.
  Purchase get _preview => Purchase(
    id: '',
    purchaseNumber: '',
    date: date,
    seller: _sellerName,
    productType: productType,
    kg: _num(kgController),
    rate: _num(rateController),
    deductions: deductions,
    dueDate: _dueDate,
  );

  double get _amount => _preview.amount;

  double get _paidNow => switch (paid) {
    _PaidNow.all => _amount > 0 ? _amount : 0,
    _PaidNow.part => _num(paidController),
    _PaidNow.later => 0,
  };

  DateTime get _dueDate {
    if (paid == _PaidNow.all) return DateTime(date.year, date.month, date.day);
    if (dueChoice == -1 && pickedDue != null) return pickedDue!;
    final days = dueChoice == -1 ? 0 : dueChoice;
    return DateTime(date.year, date.month, date.day + days);
  }

  String get _nextLot => GrowerInventoryService.instance.peekNextLotNumber();

  // ---------------------------------------------------------------------------
  // Steps

  void _toPayment() {
    final p = _preview;
    final problem = _sellerName.isEmpty
        ? 'Pick or type who you bought from.'
        : p.kg <= 0
        ? 'Enter the weight bought.'
        : p.rate <= 0
        ? 'Enter the price per kg.'
        : p.kgCut >= p.kg
        ? 'Weight deductions must be less than the weighed kg.'
        : p.amount <= 0
        ? 'Deductions must be less than the amount.'
        : null;
    setState(() {
      error = problem;
      openList = null;
      if (problem == null) step = 1;
    });
  }

  void _toBill() {
    String? problem;
    if (paid == _PaidNow.part && !(_paidNow > 0 && _paidNow < _amount)) {
      problem = 'For part payment, enter less than ${formatRupees(_amount)}.';
    } else if (paid != _PaidNow.all && dueChoice == -1 && pickedDue == null) {
      problem = 'Pick the date to pay by.';
    }
    setState(() {
      error = problem;
      if (problem == null) step = 2;
    });
  }

  Future<void> _save({required bool share}) async {
    if (saving) return;
    final Purchase purchase;
    try {
      purchase = service.recordPurchase(
        seller: _sellerName,
        productType: productType,
        kg: _num(kgController),
        rate: _num(rateController),
        deductions: List.of(deductions),
        paidNow: _paidNow,
        method: method,
        dueDate: _dueDate,
        addToStock: addToStock,
        date: date,
      );
    } on StateError catch (e) {
      setState(() => error = e.message);
      return;
    }
    if (share) {
      setState(() => saving = true);
      try {
        await Printing.sharePdf(
          bytes: await buildPurchaseSlipPdf(purchase),
          filename: 'RubberLink-${purchase.purchaseNumber}.pdf',
        );
      } catch (_) {
        // The purchase is saved either way.
      }
    }
    if (mounted) Navigator.pop(context, purchase);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      helpText: 'Purchase date',
    );
    if (picked != null && mounted) setState(() => date = picked);
  }

  Future<void> _pickDue() async {
    final first = DateTime(date.year, date.month, date.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: pickedDue ?? first.add(const Duration(days: 7)),
      firstDate: first,
      lastDate: first.add(const Duration(days: 365)),
      helpText: 'Rest to pay by',
    );
    if (picked != null && mounted) {
      setState(() {
        pickedDue = picked;
        dueChoice = -1;
        error = null;
      });
    }
  }

  Future<void> _addDeduction() async {
    setState(() => openList = null);
    final d = await showRubberSheet<SaleDeduction>(
      context,
      DeductionSheet(rate: _num(rateController)),
    );
    if (d != null && mounted) {
      setState(() {
        deductions.add(d);
        error = null;
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Layout

  @override
  Widget build(BuildContext context) {
    return SheetLayout(
      title: 'Add purchase',
      header: _progress(),
      error: error,
      secondaryAccent: step == 1,
      buttonLabel: switch (step) {
        0 => 'Next · Payment',
        1 => 'Review bill',
        _ => saving ? 'Sharing…' : 'Save and share slip',
      },
      onSave: switch (step) {
        0 => _toPayment,
        1 => _toBill,
        _ => () => _save(share: true),
      },
      secondaryLabel: switch (step) {
        0 => null,
        1 => 'Back',
        _ => 'Save only',
      },
      onSecondary: switch (step) {
        1 => () => setState(() {
          step = 0;
          error = null;
        }),
        2 => () => _save(share: false),
        _ => null,
      },
      children: switch (step) {
        0 => [..._rubberStep(), _totalCard()],
        1 => [const SizedBox(height: 10), _totalCard(), ..._paymentStep()],
        _ => _billStep(),
      },
    );
  }

  /// "Step 1 of 3 · Rubber" and the three bars under it.
  Widget _progress() {
    const titles = ['Rubber', 'Payment', 'Check the bill'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Step ${step + 1} of 3 · ${titles[step]}',
            style: const TextStyle(fontSize: 13, color: SheetStyle.labelColor),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= step ? green : const Color(0xFFD6DED8),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// Red: this is money going out.
  Widget _totalCard() {
    final p = _preview;
    final parts = [
      '${formatKg(p.paidKg)} × ₹${_plain(p.rate)}',
      if (p.cut > 0) '− ${formatRupees(p.cut)}',
    ].join(' ');
    return Container(
      margin: const EdgeInsets.only(top: 10, bottom: 4),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: red,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('You pay', style: TextStyle(color: Colors.white)),
                Text(
                  parts,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(
            p.amount > 0 ? formatRupees(p.amount) : '—',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // Step 1 --------------------------------------------------------------------

  List<Widget> _rubberStep() {
    final p = _preview;
    return [
      const SizedBox(height: 12),
      SheetTapField(
        label: 'Purchase date',
        value: formatDate(date),
        icon: Icons.event,
        onTap: _pickDate,
      ),
      const SizedBox(height: 10),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _dropBox(
              key: const Key('purchase-seller'),
              label: 'Seller',
              value: newSeller ? 'New seller' : (seller ?? 'Choose'),
              open: openList == 'seller',
              onTap: () => setState(
                () => openList = openList == 'seller' ? null : 'seller',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _dropBox(
              key: const Key('purchase-product'),
              label: 'Product',
              value: productType,
              open: openList == 'product',
              onTap: () => setState(
                () => openList = openList == 'product' ? null : 'product',
              ),
            ),
          ),
        ],
      ),
      if (openList == 'seller') _sellerList(),
      if (openList == 'product') _productList(),
      if (newSeller) ...[
        const SizedBox(height: 10),
        SheetTextField(
          label: 'Seller’s name',
          controller: newSellerController,
          hintText: 'Mohan Debnath',
          textCapitalization: TextCapitalization.words,
        ),
      ],
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: SheetTextField(
              label: 'Weighed',
              controller: kgController,
              hintText: '0',
              suffixText: 'kg',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SheetTextField(
              label: 'Price',
              controller: rateController,
              hintText: '0',
              suffixText: '₹/kg',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ),
        ],
      ),
      for (final (i, d) in deductions.indexed) _deductionRow(i, d),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: _addDeduction,
          style: TextButton.styleFrom(
            foregroundColor: green,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: const Text('+ Add deduction'),
        ),
      ),
      if (p.kgCut > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 4),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Paid weight',
                  style: TextStyle(fontSize: 13, color: SheetStyle.labelColor),
                ),
              ),
              Text(
                '${_plain(p.kg)} − ${_plain(p.kgCut)} = ${formatKg(p.paidKg)}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 6),
      Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: SwitchListTile(
          contentPadding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
          value: addToStock,
          activeThumbColor: Colors.white,
          activeTrackColor: SheetStyle.primary,
          onChanged: (v) => setState(() => addToStock = v),
          title: Text(
            addToStock ? 'Add to My Stock as $_nextLot' : 'Add to My Stock',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            addToStock
                ? '${p.paidKg > 0 ? formatKg(p.paidKg) : '0 kg'} · $productType'
                : 'Off: passed straight on, not kept in stock',
            style: const TextStyle(fontSize: 12, color: SheetStyle.labelColor),
          ),
        ),
      ),
      const SizedBox(height: 4),
    ];
  }

  Widget _dropBox({
    required Key key,
    required String label,
    required String value,
    required bool open,
    required VoidCallback onTap,
  }) => SheetFieldBox(
    key: key,
    label: label,
    focused: open,
    onTap: onTap,
    child: Row(
      children: [
        Expanded(child: Text(value, overflow: TextOverflow.ellipsis)),
        Icon(
          open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
          color: SheetStyle.labelColor,
        ),
      ],
    ),
  );

  Widget _listBox(List<Widget> rows) => Container(
    margin: const EdgeInsets.only(top: 4),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: line),
    ),
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: line),
          rows[i],
        ],
      ],
    ),
  );

  Widget _listRow(
    String text, {
    String? hint,
    bool on = false,
    Color? color,
    IconData? icon,
    required VoidCallback onTap,
  }) => InkWell(
    onTap: onTap,
    child: Container(
      color: on ? const Color(0xFFE3EEE7) : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: color ?? green),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                color: color ?? ink,
                fontWeight: on ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          if (hint != null)
            Text(
              hint,
              style: const TextStyle(
                fontSize: 12,
                color: SheetStyle.labelColor,
              ),
            ),
        ],
      ),
    ),
  );

  Widget _sellerList() {
    String? hintFor(String s) {
      final owe = service.owedTo(s);
      if (owe > 0.5) return 'you owe ${formatRupees(owe)}';
      final last = service.lastPurchaseFrom(s);
      return last == null ? null : 'last bought ${formatShortDate(last)}';
    }

    return _listBox([
      for (final s in service.sellers.reversed)
        _listRow(
          s,
          hint: hintFor(s),
          on: !newSeller && s == seller,
          onTap: () => setState(() {
            seller = s;
            newSeller = false;
            openList = null;
            error = null;
          }),
        ),
      _listRow(
        'New seller',
        icon: Icons.add,
        color: green,
        onTap: () => setState(() {
          newSeller = true;
          openList = null;
        }),
      ),
    ]);
  }

  Widget _productList() => _listBox([
    for (final p in StockProducts.all)
      _listRow(
        p,
        on: p == productType,
        onTap: () => setState(() {
          productType = p;
          openList = null;
        }),
      ),
  ]);

  Widget _deductionRow(int i, SaleDeduction d) => Container(
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: d.isKg ? const Color(0xFFE6F1FB) : const Color(0xFFFCEBEB),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            d.isKg ? 'kg' : '₹',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: d.isKg ? const Color(0xFF0C447C) : const Color(0xFF791F1F),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(d.reason)),
        Text(
          d.isKg ? '− ${formatKg(d.amount)}' : '− ${formatRupees(d.amount)}',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: d.isKg ? blue : red,
          ),
        ),
        IconButton(
          tooltip: 'Remove ${d.reason}',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.close, size: 18, color: Color(0xFFA4AEA8)),
          onPressed: () => setState(() => deductions.removeAt(i)),
        ),
      ],
    ),
  );

  // Step 2 --------------------------------------------------------------------

  List<Widget> _paymentStep() {
    final left = _amount - _paidNow;
    return [
      const SheetSection('Paid now?'),
      SheetSegment<_PaidNow>(
        options: _PaidNow.values,
        selected: paid,
        labelOf: (p) => switch (p) {
          _PaidNow.all => 'All paid',
          _PaidNow.part => 'Part',
          _PaidNow.later => 'Later',
        },
        onSelected: (p) => setState(() {
          paid = p;
          error = null;
        }),
      ),
      if (paid == _PaidNow.part) ...[
        const SizedBox(height: 10),
        SheetTextField(
          label: 'Paid now',
          controller: paidController,
          hintText: '0',
          suffixText: '₹',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
      ],
      if (paid != _PaidNow.later) ...[
        const SizedBox(height: 10),
        SheetChoiceChips<String>(
          pill: true,
          options: PurchaseService.paymentMethods,
          selected: method,
          labelOf: (m) => m,
          onSelected: (m) => setState(() => method = m),
        ),
      ],
      if (paid != _PaidNow.all) ...[
        const SheetSection('Rest to pay by'),
        SheetChoiceChips<int>(
          pill: true,
          options: _dueChoices,
          selected: dueChoice,
          labelOf: (d) => switch (d) {
            0 => 'Today',
            -1 => pickedDue == null ? 'Pick date' : formatShortDate(pickedDue!),
            _ => '$d days',
          },
          onSelected: (d) {
            if (d == -1) {
              _pickDue();
            } else {
              setState(() {
                dueChoice = d;
                error = null;
              });
            }
          },
        ),
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text('You owe ${formatRupees(left > 0 ? left : 0)} by'),
              ),
              Text(
                dueChoice == -1 && pickedDue == null
                    ? 'Pick a date'
                    : formatDate(_dueDate),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: orange,
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 12),
    ];
  }

  // Step 3 --------------------------------------------------------------------

  List<Widget> _billStep() {
    final p = _preview;
    final paidNow = _paidNow;
    final left = p.amount - paidNow;
    const mono = TextStyle(
      fontSize: 13,
      height: 1.35,
      color: ink,
      fontFamily: 'monospace',
      fontFamilyFallback: ['RobotoMono', 'Courier New', 'Courier'],
    );

    Widget row(String k, String v, {bool bold = false, Color? color}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  k,
                  style: mono.copyWith(
                    fontWeight: bold ? FontWeight.w700 : null,
                    color: color,
                  ),
                ),
              ),
              Text(
                v,
                style: mono.copyWith(
                  fontWeight: bold ? FontWeight.w700 : null,
                  color: color,
                ),
              ),
            ],
          ),
        );

    Widget editRow(String text) => Row(
      children: [
        Expanded(
          child: Text(text, style: mono.copyWith(fontWeight: FontWeight.w600)),
        ),
        TextButton(
          onPressed: () => setState(() {
            step = 0;
            error = null;
          }),
          style: TextButton.styleFrom(
            foregroundColor: green,
            visualDensity: VisualDensity.compact,
          ),
          child: const Text('Edit'),
        ),
      ],
    );

    Widget dashes() => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: LayoutBuilder(
        builder: (context, c) => Row(
          children: [
            for (var i = 0; i < c.maxWidth ~/ 8; i++) ...[
              Container(width: 4, height: 1, color: const Color(0xFFC9D2CC)),
              const SizedBox(width: 4),
            ],
          ],
        ),
      ),
    );

    return [
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            editRow(formatDate(date)),
            editRow(p.seller),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                children: [
                  dashes(),
                  row('$productType weighed', formatKg(p.kg)),
                  for (final d in deductions.where((d) => d.isKg))
                    row(d.reason, '−${formatKg(d.amount)}', color: blue),
                  row(
                    '${formatKg(p.paidKg)} × ₹${_plain(p.rate)}',
                    formatRupees(p.gross),
                    bold: deductions.isNotEmpty,
                  ),
                  for (final d in deductions.where((d) => !d.isKg))
                    row(d.reason, '−${formatRupees(d.amount)}', color: red),
                  dashes(),
                  row('Total', formatRupees(p.amount), bold: true),
                  if (paidNow > 0)
                    row('Paid now ($method)', formatRupees(paidNow)),
                  if (left > 0.5)
                    row(
                      'Owe by ${formatDate(_dueDate)}',
                      formatRupees(left),
                      bold: true,
                      color: orange,
                    )
                  else
                    row('Fully paid', '✓', color: green),
                ],
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
        child: Text(
          addToStock
              ? '${formatKg(p.paidKg)} added to My Stock as $_nextLot.'
              : 'Not added to My Stock.',
          style: const TextStyle(fontSize: 12, color: SheetStyle.labelColor),
        ),
      ),
      Center(
        child: TextButton(
          onPressed: () => setState(() {
            step = 1;
            error = null;
          }),
          style: TextButton.styleFrom(foregroundColor: SheetStyle.labelColor),
          child: const Text('Back to payment'),
        ),
      ),
    ];
  }
}
