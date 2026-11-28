import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/stock_entry.dart';
import '../../services/grower_inventory_service.dart';
import '../../widgets/sheet_widgets.dart';

/// Opens the Adjust Qty sheet for [stock]. Returns true when saved.
Future<bool> showAdjustQuantitySheet(
  BuildContext context,
  StockEntry stock,
) async {
  final saved = await showRubberSheet<bool>(
    context,
    AdjustQuantitySheet(stock: stock),
  );
  return saved == true;
}

class AdjustQuantitySheet extends StatefulWidget {
  final StockEntry stock;

  const AdjustQuantitySheet({super.key, required this.stock});

  @override
  State<AdjustQuantitySheet> createState() => _AdjustQuantitySheetState();
}

class _AdjustQuantitySheetState extends State<AdjustQuantitySheet> {
  static const reasons = ['Drying loss', 'Damaged', 'Reweighed', 'Other'];

  final _formKey = GlobalKey<FormState>();
  final inventory = GrowerInventoryService.instance;

  /// These can only make a lot lighter, never heavier.
  static const lossOnly = {'Drying loss', 'Damaged'};

  final amountController = TextEditingController();
  final otherController = TextEditingController();

  bool reduce = true;
  String selectedReason = reasons.first;
  String? saveError;

  StockEntry get stock => widget.stock;

  /// How much the lot can lose: what isn't sold or in a listing.
  double get maxReduce =>
      stock.currentQuantity -
      stock.soldQuantity -
      inventory.listedQuantityForStock(stock.stockId);

  double? get amount {
    final value = double.tryParse(amountController.text.trim());
    return value == null || value <= 0 ? null : value;
  }

  @override
  void initState() {
    super.initState();
    // Redraw the new-weight preview as the amount is typed.
    amountController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    amountController.dispose();
    otherController.dispose();
    super.dispose();
  }

  void _pickChange(bool isReduce) {
    setState(() {
      reduce = isReduce;
      // Adding can't be a loss: move off Drying loss / Damaged.
      if (!isReduce && lossOnly.contains(selectedReason)) {
        selectedReason = 'Reweighed';
      }
    });
  }

  void _save() {
    setState(() => saveError = null);
    if (!_formKey.currentState!.validate()) return;

    final reason = selectedReason == 'Other'
        ? 'Other · ${otherController.text.trim()}'
        : selectedReason;

    try {
      inventory.adjustStock(stock.stockId, reduce ? -amount! : amount!, reason);
    } on StateError catch (error) {
      setState(() => saveError = error.message);
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, true);
    messenger.showSnackBar(const SnackBar(content: Text('Quantity adjusted')));
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: SheetLayout(
        title: 'Adjust ${stock.lotNumber}',
        subtitle:
            '${stock.productType} · current weight '
            '${formatKg(stock.currentQuantity)}',
        buttonLabel: 'Save Adjustment',
        onSave: _save,
        error: saveError,
        children: [
          const SheetSection('Change'),
          SheetChoiceChips<bool>(
            options: const [true, false],
            selected: reduce,
            labelOf: (isReduce) => isReduce ? 'Reduce' : 'Add',
            iconOf: (isReduce) => isReduce ? Icons.remove : Icons.add,
            onSelected: _pickChange,
          ),
          const SizedBox(height: 10),
          SheetTextField(
            label: 'Amount',
            controller: amountController,
            autofocus: true,
            hintText: '12',
            suffixText: 'kg',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (_) {
              if (amount == null) return 'Enter an amount greater than zero.';
              if (reduce && amount! > maxReduce + 0.000001) {
                return 'You can reduce by at most ${formatKg(maxReduce)}.';
              }
              return null;
            },
          ),

          const SheetSection('Reason'),
          SheetChoiceChips<String>(
            options: reasons,
            selected: selectedReason,
            labelOf: (reason) => reason,
            enabledOf: (reason) => reduce || !lossOnly.contains(reason),
            onSelected: (reason) => setState(() => selectedReason = reason),
          ),
          if (!reduce)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Drying loss and Damaged can only reduce a lot.',
                style: TextStyle(fontSize: 12, color: SheetStyle.labelColor),
              ),
            ),
          // Only "Other" needs words; the other chips are the reason.
          if (selectedReason == 'Other') ...[
            const SizedBox(height: 10),
            SheetTextField(
              key: const ValueKey('other'),
              label: 'What happened?',
              controller: otherController,
              hintText: 'Rain damage in store',
              textCapitalization: TextCapitalization.sentences,
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Describe what happened.'
                  : null,
            ),
          ],

          const SizedBox(height: 14),
          _buildPreview(),
        ],
      ),
    );
  }

  /// "New weight 500 kg → 488 kg", or a red warning if too much.
  Widget _buildPreview() {
    final value = amount;
    final tooMuch = value != null && reduce && value > maxReduce + 0.000001;
    final newWeight = value == null
        ? null
        : stock.currentQuantity + (reduce ? -value : value);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: tooMuch ? const Color(0xFFFCEBEB) : Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: tooMuch
          ? Text(
              'Only ${formatKg(maxReduce)} can be removed. The rest is '
              'already listed or sold.',
              style: TextStyle(color: Colors.red.shade800, fontSize: 13),
            )
          : Row(
              children: [
                const Text(
                  'New weight',
                  style: TextStyle(color: SheetStyle.labelColor, fontSize: 13),
                ),
                const SizedBox(width: 8),
                // One text block, right-aligned, so it wraps with large
                // system fonts instead of overflowing.
                Expanded(
                  child: Text.rich(
                    textAlign: TextAlign.right,
                    newWeight == null
                        ? TextSpan(
                            text: formatKg(stock.currentQuantity),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          )
                        : TextSpan(
                            children: [
                              TextSpan(
                                text: formatKg(stock.currentQuantity),
                                style: const TextStyle(
                                  color: Color(0xFF9AA39C),
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                              // An icon, not "→": some fonts lack the arrow.
                              const WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 6),
                                  child: Icon(
                                    Icons.arrow_forward,
                                    size: 16,
                                    color: SheetStyle.labelColor,
                                  ),
                                ),
                              ),
                              TextSpan(
                                text: formatKg(newWeight),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: SheetStyle.primary,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
    );
  }
}
