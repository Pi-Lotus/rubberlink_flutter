import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/expense.dart';
import '../../services/expense_service.dart';
import '../../widgets/sheet_widgets.dart';

/// Opens the Add expense form. Returns the saved expense, or null.
Future<Expense?> showAddExpenseSheet(BuildContext context) =>
    showRubberSheet<Expense>(context, const AddExpenseSheet());

/// Records a farm expense: the date, a name box that drops down a list
/// (and takes a new name), and the amount.
class AddExpenseSheet extends StatefulWidget {
  const AddExpenseSheet({super.key});

  @override
  State<AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<AddExpenseSheet> {
  static const green = Color(0xFF1F6B45);
  static const line = Color(0xFFE5EAE6);

  final service = ExpenseService.instance;
  final nameController = TextEditingController();
  final nameFocus = FocusNode();
  final amountController = TextEditingController();
  DateTime date = DateTime.now();

  /// The list under the name box is showing.
  bool open = false;

  /// The grower typed in the name box, so the list is narrowed.
  bool typing = false;
  String? error;

  @override
  void initState() {
    super.initState();
    nameFocus.addListener(() {
      if (nameFocus.hasFocus && !open) setState(() => open = true);
    });
  }

  @override
  void dispose() {
    nameController.dispose();
    nameFocus.dispose();
    amountController.dispose();
    super.dispose();
  }

  String get _name => nameController.text.trim();

  bool _isName(String n) => _name.toLowerCase() == n.toLowerCase();

  void _choose(String n) {
    setState(() {
      nameController.text = n;
      open = false;
      typing = false;
      error = null;
    });
    nameFocus.unfocus();
  }

  void _toggle() {
    if (open) {
      setState(() {
        open = false;
        typing = false;
      });
      nameFocus.unfocus();
    } else {
      nameFocus.requestFocus();
      setState(() => open = true);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (picked != null && mounted) setState(() => date = picked);
  }

  void _save() {
    try {
      final e = service.add(
        name: _name,
        amount: double.tryParse(amountController.text.trim()) ?? 0,
        date: date,
      );
      Navigator.pop(context, e);
    } on StateError catch (err) {
      setState(() => error = err.message);
    }
  }

  Widget _nameBox() => SheetFieldBox(
    label: 'Expense',
    focused: open,
    onTap: _toggle,
    child: Row(
      children: [
        Expanded(
          child: TextField(
            key: const Key('expense-name'),
            controller: nameController,
            focusNode: nameFocus,
            textCapitalization: TextCapitalization.sentences,
            cursorColor: green,
            style: const TextStyle(fontSize: 15, height: 1.3),
            decoration: const InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              hintText: 'Choose or type a name',
              hintStyle: TextStyle(color: SheetStyle.hint),
            ),
            onChanged: (_) => setState(() {
              open = true;
              typing = true;
              error = null;
            }),
            onSubmitted: (_) => _choose(_name),
          ),
        ),
        GestureDetector(
          onTap: _toggle,
          child: Icon(
            open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
            color: SheetStyle.labelColor,
          ),
        ),
      ],
    ),
  );

  Widget _option(String text, {String? value, IconData? icon}) {
    final on = value == null && !typing && _isName(text);
    return InkWell(
      onTap: () => _choose(value ?? text),
      child: Container(
        width: double.infinity,
        color: on ? const Color(0xFFE3EEE7) : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            if (on || icon != null) ...[
              Icon(on ? Icons.check : icon, size: 18, color: green),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                  color: on || icon != null ? green : const Color(0xFF1D2420),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heading(String text) => Container(
    width: double.infinity,
    color: const Color(0xFFF3F6F3),
    padding: const EdgeInsets.fromLTRB(14, 5, 14, 5),
    child: Text(
      text,
      style: const TextStyle(fontSize: 11, color: SheetStyle.labelColor),
    ),
  );

  Widget _list() {
    bool match(String n) =>
        !typing || n.toLowerCase().contains(_name.toLowerCase());
    final often = ExpenseService.usedOftenNames.where(match).toList();
    final more = service.moreNames.where(match).toList();
    final exact = service.allNames.any(_isName);

    final rows = <Widget>[
      if (often.isNotEmpty && !typing) _heading('Used often'),
      for (final n in often) _option(n),
      if (more.isNotEmpty && !typing) _heading('More'),
      for (final n in more) _option(n),
      if (typing && _name.isNotEmpty && !exact)
        _option('Add "$_name" as new', value: _name, icon: Icons.add)
      else if (!typing)
        InkWell(
          onTap: () {
            setState(() {
              nameController.clear();
              typing = true;
            });
            nameFocus.requestFocus();
          },
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Icon(Icons.add, size: 18, color: green),
                SizedBox(width: 8),
                Text('New expense name', style: TextStyle(color: green)),
              ],
            ),
          ),
        ),
    ];

    return Container(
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
  }

  @override
  Widget build(BuildContext context) {
    return SheetLayout(
      title: 'Add expense',
      subtitle: 'Farm costs like fertiliser, acid and tools',
      error: error,
      buttonLabel: 'Save expense',
      onSave: _save,
      children: [
        const SizedBox(height: 12),
        SheetTapField(
          label: 'Expense date',
          value: formatDate(date),
          icon: Icons.event,
          onTap: _pickDate,
        ),
        const SizedBox(height: 10),
        _nameBox(),
        if (open) _list(),
        const SizedBox(height: 10),
        SheetTextField(
          label: 'Amount',
          controller: amountController,
          hintText: '1200',
          suffixText: '₹',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
      ],
    );
  }
}
