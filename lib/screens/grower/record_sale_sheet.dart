import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/formatters.dart';
import '../../models/sale.dart';
import '../../models/sell_listing.dart';
import '../../models/stock_entry.dart';
import '../../services/grower_inventory_service.dart';
import '../../services/sale_slip_pdf.dart';
import '../../services/sales_service.dart';
import '../../widgets/sheet_widgets.dart';

enum _PaidNow { all, part, later }

/// Records a sale in three steps: rubber and deductions, payment and due
/// date, then a bill to check. With [listingId] it is "Mark as sold" for
/// that listing; without it, a sale made outside the app. Returns the new
/// sale.
Future<Sale?> showRecordSaleSheet(BuildContext context, {String? listingId}) {
  return showRubberSheet<Sale>(context, RecordSaleSheet(listingId: listingId));
}

class RecordSaleSheet extends StatefulWidget {
  final String? listingId;

  const RecordSaleSheet({super.key, this.listingId});

  @override
  State<RecordSaleSheet> createState() => _RecordSaleSheetState();
}

class _RecordSaleSheetState extends State<RecordSaleSheet> {
  static const green = Color(0xFF1F6B45);
  static const orange = Color(0xFFB87512);
  static const red = Color(0xFFB5473A);
  static const blue = Color(0xFF185FA5);
  static const ink = Color(0xFF1D2420);
  static const line = Color(0xFFE5EAE6);

  /// Due date choices: days after the sale, or a picked day (-1).
  static const _dueChoices = [0, 7, 15, 30, -1];

  final sales = SalesService.instance;
  late final SellListing? listing;

  final newBuyerController = TextEditingController();
  final kgController = TextEditingController();
  final rateController = TextEditingController();
  final paidController = TextEditingController();

  int step = 0;
  DateTime date = DateTime.now();
  String? buyer;
  bool newBuyer = false;
  String productType = StockProducts.all[1];

  /// Which drop-down list is open: 'buyer', 'product' or null.
  String? openList;
  final List<SaleDeduction> deductions = [];
  _PaidNow paid = _PaidNow.all;
  String method = SalesService.paymentMethods.first;
  int dueChoice = 0;
  DateTime? pickedDue;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    listing = widget.listingId == null
        ? null
        : GrowerInventoryService.instance.listingById(widget.listingId!);
    final l = listing;
    if (l != null) {
      productType = l.productType;
      kgController.text = _plain(l.listedQuantity);
      rateController.text = _plain(l.askingPrice);
      // "Within 7 days" listings usually aren't paid on the spot.
      if (l.terms?.paymentTiming == PaymentTiming.within7Days) {
        paid = _PaidNow.later;
        dueChoice = 7;
      }
    }
    if (sales.buyers.isEmpty) {
      newBuyer = true;
    } else {
      buyer = sales.buyers.last;
    }
    for (final c in [kgController, rateController, paidController]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    newBuyerController.dispose();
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

  String get _buyerName =>
      newBuyer ? newBuyerController.text.trim() : (buyer ?? '');

  /// The sale as it stands, for the totals and the bill.
  Sale get _preview => Sale(
    id: '',
    saleNumber: '',
    date: date,
    buyer: _buyerName,
    productType: productType,
    kg: _num(kgController),
    rate: _num(rateController),
    deductions: deductions,
    dueDate: _dueDate,
  );

  double get _net => _preview.net;

  double get _paidNow => switch (paid) {
    _PaidNow.all => _net > 0 ? _net : 0,
    _PaidNow.part => _num(paidController),
    _PaidNow.later => 0,
  };

  DateTime get _dueDate {
    if (paid == _PaidNow.all) return DateTime(date.year, date.month, date.day);
    if (dueChoice == -1 && pickedDue != null) return pickedDue!;
    final days = dueChoice == -1 ? 0 : dueChoice;
    return DateTime(date.year, date.month, date.day + days);
  }

  // ---------------------------------------------------------------------------
  // Steps

  void _toPayment() {
    final s = _preview;
    final problem = _buyerName.isEmpty
        ? 'Pick or type the buyer.'
        : s.kg <= 0
        ? 'Enter the weighed kg.'
        : s.rate <= 0
        ? 'Enter the price per kg.'
        : s.kgCut >= s.kg
        ? 'Weight deductions must be less than the weighed kg.'
        : s.net <= 0
        ? 'Deductions must be less than the sale amount.'
        : null;
    setState(() {
      error = problem;
      openList = null;
      if (problem == null) step = 1;
    });
  }

  void _toBill() {
    String? problem;
    if (paid == _PaidNow.part && !(_paidNow > 0 && _paidNow < _net)) {
      problem = 'For part payment, enter less than ${formatRupees(_net)}.';
    } else if (paid != _PaidNow.all && dueChoice == -1 && pickedDue == null) {
      problem = 'Pick the due date.';
    }
    setState(() {
      error = problem;
      if (problem == null) step = 2;
    });
  }

  Future<void> _save({required bool share}) async {
    if (saving) return;
    final l = listing;
    final Sale sale;
    try {
      sale = l != null
          ? sales.recordListingSale(
              listingId: l.listingId,
              buyer: _buyerName,
              kg: _num(kgController),
              rate: _num(rateController),
              deductions: List.of(deductions),
              paidNow: _paidNow,
              method: method,
              date: date,
              dueDate: _dueDate,
            )
          : sales.recordOutsideSale(
              buyer: _buyerName,
              productType: productType,
              kg: _num(kgController),
              rate: _num(rateController),
              deductions: List.of(deductions),
              paidNow: _paidNow,
              method: method,
              dueDate: _dueDate,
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
          bytes: await buildSaleSlipPdf(sale),
          filename: 'RubberLink-${sale.saleNumber}.pdf',
        );
      } catch (_) {
        // The sale is saved either way; sharing can be done from its slip.
      }
    }
    if (mounted) Navigator.pop(context, sale);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      helpText: 'Sale date',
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
      helpText: 'Rest due by',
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
    final l = listing;
    return SheetLayout(
      title: l == null ? 'Record sale' : 'Mark ${l.displayId} as sold',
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

  Widget _totalCard() {
    final s = _preview;
    final parts = [
      '${formatKg(s.paidKg)} × ₹${_plain(s.rate)}',
      if (s.cut > 0) '− ${formatRupees(s.cut)}',
    ].join(' ');
    return Container(
      margin: const EdgeInsets.only(top: 10, bottom: 4),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: green,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('You get', style: TextStyle(color: Colors.white)),
                Text(
                  parts,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(
            s.net > 0 ? formatRupees(s.net) : '—',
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
    final l = listing;
    final s = _preview;
    String? kgNote;
    var kgNoteRed = false;
    if (l != null && s.kg > 0) {
      if (s.kg < l.listedQuantity - 0.0001) {
        kgNote =
            '${formatKg(l.listedQuantity - s.kg)} less than listed. It goes back to available in its lots.';
      } else if (s.kg > l.listedQuantity + 0.0001) {
        kgNote = 'More than the ${formatKg(l.listedQuantity)} listed.';
        kgNoteRed = true;
      }
    }

    return [
      const SizedBox(height: 12),
      SheetTapField(
        label: 'Sale date',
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
              key: const Key('sale-buyer'),
              label: 'Buyer',
              value: newBuyer ? 'New buyer' : (buyer ?? 'Choose'),
              open: openList == 'buyer',
              onTap: () => setState(
                () => openList = openList == 'buyer' ? null : 'buyer',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: l != null
                ? SheetFieldBox(label: 'Product', child: Text(productType))
                : _dropBox(
                    key: const Key('sale-product'),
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
      if (openList == 'buyer') _buyerList(),
      if (openList == 'product') _productList(),
      if (newBuyer) ...[
        const SizedBox(height: 10),
        SheetTextField(
          label: 'Buyer’s name',
          controller: newBuyerController,
          hintText: 'Ratan Traders',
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
      if (kgNote != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            kgNote,
            style: TextStyle(
              fontSize: 12,
              color: kgNoteRed ? Colors.red.shade700 : SheetStyle.labelColor,
            ),
          ),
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
      if (s.kgCut > 0)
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
                '${_plain(s.kg)} − ${_plain(s.kgCut)} = ${formatKg(s.paidKg)}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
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

  Widget _buyerList() {
    String? hintFor(String b) {
      final owes = sales.dueFrom(b);
      if (owes > 0.5) return 'owes ${formatRupees(owes)}';
      final last = sales.lastSaleTo(b);
      return last == null ? null : 'last sale ${formatShortDate(last)}';
    }

    return _listBox([
      for (final b in sales.buyers.reversed)
        _listRow(
          b,
          hint: hintFor(b),
          on: !newBuyer && b == buyer,
          onTap: () => setState(() {
            buyer = b;
            newBuyer = false;
            openList = null;
            error = null;
          }),
        ),
      _listRow(
        'New buyer',
        icon: Icons.add,
        color: green,
        onTap: () => setState(() {
          newBuyer = true;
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
    final left = _net - _paidNow;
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
          label: 'Got now',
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
          options: SalesService.paymentMethods,
          selected: method,
          labelOf: (m) => m,
          onSelected: (m) => setState(() => method = m),
        ),
      ],
      if (paid != _PaidNow.all) ...[
        const SheetSection('Rest due by'),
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
                child: Text('${formatRupees(left > 0 ? left : 0)} due on'),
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
    final s = _preview;
    final got = _paidNow;
    final left = s.net - got;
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
            editRow(s.buyer),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                children: [
                  dashes(),
                  row('$productType weighed', formatKg(s.kg)),
                  for (final d in deductions.where((d) => d.isKg))
                    row(d.reason, '−${formatKg(d.amount)}', color: blue),
                  row(
                    '${formatKg(s.paidKg)} × ₹${_plain(s.rate)}',
                    formatRupees(s.gross),
                    bold: deductions.isNotEmpty,
                  ),
                  for (final d in deductions.where((d) => !d.isKg))
                    row(d.reason, '−${formatRupees(d.amount)}', color: red),
                  dashes(),
                  row('Total', formatRupees(s.net), bold: true),
                  if (got > 0) row('Got now ($method)', formatRupees(got)),
                  if (left > 0.5)
                    row(
                      'Due ${formatDate(_dueDate)}',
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
      if (listing != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
          child: Text(
            'My Stock goes down by the weighed ${formatKg(s.kg)}.',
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

/// Small sheet to add one deduction: weight (kg) or money (₹), a reason
/// and the amount. Pops a [SaleDeduction].
class DeductionSheet extends StatefulWidget {
  /// Price per kg, to show what a kg cut costs.
  final double rate;

  const DeductionSheet({super.key, required this.rate});

  @override
  State<DeductionSheet> createState() => DeductionSheetState();
}

class DeductionSheetState extends State<DeductionSheet> {
  DeductionKind kind = DeductionKind.kg;
  String reason = SalesService.kgCutReasons.first;
  final amountController = TextEditingController();
  String? error;

  @override
  void initState() {
    super.initState();
    amountController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    amountController.dispose();
    super.dispose();
  }

  double get _amount => double.tryParse(amountController.text.trim()) ?? 0;

  void _add() {
    if (_amount <= 0) {
      setState(() => error = 'Enter how much is cut.');
      return;
    }
    Navigator.pop(
      context,
      SaleDeduction(kind: kind, reason: reason, amount: _amount),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isKg = kind == DeductionKind.kg;
    final reasons = isKg
        ? SalesService.kgCutReasons
        : SalesService.moneyCutReasons;
    final hint = isKg
        ? (_amount > 0 && widget.rate > 0
              ? '= ${formatRupees(_amount * widget.rate)} less at ₹${widget.rate.round()}/kg'
              : 'Taken off the weight before pricing')
        : 'Taken off the amount after pricing';

    return SheetLayout(
      title: 'Add deduction',
      error: error,
      buttonLabel: 'Add',
      onSave: _add,
      secondaryLabel: 'Cancel',
      onSecondary: () => Navigator.pop(context),
      children: [
        const SizedBox(height: 10),
        SheetSegment<DeductionKind>(
          options: DeductionKind.values,
          selected: kind,
          labelOf: (k) => k == DeductionKind.kg ? 'Weight (kg)' : 'Money (₹)',
          onSelected: (k) => setState(() {
            kind = k;
            reason =
                (k == DeductionKind.kg
                        ? SalesService.kgCutReasons
                        : SalesService.moneyCutReasons)
                    .first;
            error = null;
          }),
        ),
        const SheetSection('Why'),
        SheetChoiceChips<String>(
          pill: true,
          options: reasons,
          selected: reason,
          labelOf: (r) => r,
          onSelected: (r) => setState(() => reason = r),
        ),
        const SizedBox(height: 10),
        SheetTextField(
          key: ValueKey(kind),
          label: isKg ? 'Weight cut' : 'Amount cut',
          controller: amountController,
          hintText: '0',
          suffixText: isKg ? 'kg' : '₹',
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
          child: Text(
            hint,
            style: const TextStyle(fontSize: 12, color: SheetStyle.labelColor),
          ),
        ),
      ],
    );
  }
}
