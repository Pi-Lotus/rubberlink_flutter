import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/stock_entry.dart';
import '../../services/grower_inventory_service.dart';
import '../../widgets/sheet_widgets.dart';

/// Opens the Add Stock form as a bottom sheet over the current screen.
/// Pass [stock] to edit an existing lot. Returns true when saved.
Future<bool> showAddStockSheet(
  BuildContext context, {
  StockEntry? stock,
}) async {
  final saved = await showRubberSheet<bool>(
    context,
    AddStockSheet(stock: stock),
  );
  return saved == true;
}

class AddStockSheet extends StatefulWidget {
  final StockEntry? stock;

  const AddStockSheet({super.key, this.stock});

  @override
  State<AddStockSheet> createState() => _AddStockSheetState();
}

class _AddStockSheetState extends State<AddStockSheet> {
  final _formKey = GlobalKey<FormState>();
  final inventory = GrowerInventoryService.instance;

  final quantityController = TextEditingController();
  final remarksController = TextEditingController();

  String selectedProduct = 'RSS 4';
  StockSource selectedSource = StockSource.ownPlantation;

  /// Shown above the save button. A snackbar would be hidden by the sheet.
  String? saveError;

  bool get isEditing => widget.stock != null;

  /// Part of the lot is already listed or sold.
  bool get isCommitted =>
      isEditing && inventory.isStockCommitted(widget.stock!.stockId);

  @override
  void initState() {
    super.initState();

    final stock = widget.stock;
    if (stock != null) {
      selectedProduct = stock.productType;
      selectedSource = stock.source;
      quantityController.text = stock.quantity == stock.quantity.roundToDouble()
          ? stock.quantity.toStringAsFixed(0)
          : stock.quantity.toString();
      remarksController.text = stock.remarks ?? '';
    }
  }

  @override
  void dispose() {
    quantityController.dispose();
    remarksController.dispose();
    super.dispose();
  }

  String? get _remarks {
    final text = remarksController.text.trim();
    return text.isEmpty ? null : text;
  }

  void saveStock() {
    setState(() => saveError = null);

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final quantity = double.parse(quantityController.text.trim());

    try {
      if (isEditing) {
        inventory.updateStockEntry(
          widget.stock!.copyWith(
            productType: selectedProduct,
            quantity: quantity,
            source: selectedSource,
            remarks: () => _remarks,
          ),
        );
      } else {
        inventory.addStockEntry(
          StockEntry(
            stockId: inventory.generateStockId(),
            lotNumber: inventory.generateLotNumber(),
            productType: selectedProduct,
            quantity: quantity,
            // The lot is dated when it is created.
            productionDate: DateTime.now(),
            dateRecorded: DateTime.now(),
            source: selectedSource,
            remarks: _remarks,
          ),
        );
      }
    } on StateError catch (error) {
      setState(() => saveError = error.message);
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, true);
    messenger.showSnackBar(
      SnackBar(content: Text(isEditing ? 'Stock updated' : 'Stock added')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final adjustedNote = isEditing && widget.stock!.adjustments.isNotEmpty;

    return Form(
      key: _formKey,
      child: SheetLayout(
        title: isEditing ? 'Edit ${widget.stock!.lotNumber}' : 'Add Stock',
        buttonLabel: isEditing ? 'Save Changes' : 'Save Stock',
        onSave: saveStock,
        error: saveError,
        children: [
          // Product type
          const SheetSection('Product Type'),
          SheetChoiceChips<String>(
            options: StockProducts.all,
            selected: selectedProduct,
            labelOf: (product) => product,
            onSelected: isCommitted
                ? null
                : (product) => setState(() => selectedProduct = product),
          ),
          if (isCommitted)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Product type can\'t change: part of this lot is listed or sold.',
                style: TextStyle(fontSize: 12, color: SheetStyle.labelColor),
              ),
            ),

          // Lot details
          const SheetSection('Lot details'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SheetTextField(
                  label: 'Quantity',
                  controller: quantityController,
                  hintText: '500',
                  suffixText: 'kg',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (value) {
                    final quantity = double.tryParse(value?.trim() ?? '');
                    if (quantity == null || quantity <= 0) {
                      return 'Enter a valid quantity.';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SheetDropdownField<StockSource>(
                  label: 'Source',
                  value: selectedSource,
                  options: StockSource.values,
                  labelOf: (source) => source.label,
                  onChanged: (source) =>
                      setState(() => selectedSource = source),
                ),
              ),
            ],
          ),
          if (adjustedNote)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Quantity is the weight when first recorded. Use '
                'Adjust Qty on the details screen for later changes.',
                style: TextStyle(fontSize: 12, color: SheetStyle.labelColor),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              isEditing
                  ? 'Created on ${formatDate(widget.stock!.productionDate)}.'
                  : 'The lot is dated today when you save it.',
              style: const TextStyle(
                fontSize: 12,
                color: SheetStyle.labelColor,
              ),
            ),
          ),

          // Remarks
          const SheetSection('Remarks (optional)'),
          SheetTextField(
            label: 'Remarks',
            controller: remarksController,
            hintText: 'Well smoked, dry.',
            minLines: 4,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
          ),
        ],
      ),
    );
  }
}
