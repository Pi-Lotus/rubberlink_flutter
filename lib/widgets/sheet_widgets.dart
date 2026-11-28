import 'package:flutter/material.dart';

/// Shared look for RubberLink bottom sheets (Add Stock, Adjust Qty…):
/// pale green sheet, white rounded fields, chips, pinned save button.
class SheetStyle {
  static const Color background = Color(0xFFEFF4EE);
  static const Color divider = Color(0xFFD9E1DB);
  static const Color chipBorder = Color(0xFFD5DDD7);
  static const Color labelColor = Color(0xFF5D6A61);
  static const Color primary = Color(0xFF1F6B45);

  static const Color hint = Color(0xFF9AA39C);
}

/// Opens [child] in a RubberLink-styled bottom sheet.
Future<T?> showRubberSheet<T>(BuildContext context, Widget child) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: SheetStyle.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => child,
  );
}

/// Title, scrolling content and a save area pinned above the
/// keyboard / phone navigation bar.
class SheetLayout extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final String? error;

  /// Main button; leave null for a read-only sheet.
  final String? buttonLabel;
  final VoidCallback? onSave;

  /// Optional outlined button shown left of the main one.
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  /// Green outline and text on the secondary button (e.g. Back).
  final bool secondaryAccent;

  /// Shown under the title (e.g. a progress bar).
  final Widget? header;

  /// Pinned just above the buttons (e.g. a running total).
  final Widget? aboveButton;

  const SheetLayout({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    this.error,
    this.buttonLabel,
    this.onSave,
    this.secondaryLabel,
    this.onSecondary,
    this.secondaryAccent = false,
    this.header,
    this.aboveButton,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Lift the sheet above the keyboard.
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  ?header,
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: 13,
                        color: SheetStyle.labelColor,
                      ),
                    ),
                  ...children,
                ],
              ),
            ),
          ),

          // Floating save area: no divider line. SafeArea lifts it above
          // the phone's navigation bar (nothing extra while the keyboard is
          // open), and the padding adds a clear gap on top of that.
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ?aboveButton,
                  if (buttonLabel != null)
                    Row(
                      children: [
                        if (secondaryLabel != null) ...[
                          Expanded(
                            flex: 10,
                            child: SizedBox(
                              height: 50,
                              child: OutlinedButton(
                                onPressed: onSecondary,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: secondaryAccent
                                      ? SheetStyle.primary
                                      : const Color(0xFF1D2420),
                                  backgroundColor: Colors.white,
                                  side: secondaryAccent
                                      ? const BorderSide(
                                          color: SheetStyle.primary,
                                          width: 1.5,
                                        )
                                      : const BorderSide(
                                          color: chipBorderColor,
                                        ),
                                  shape: const StadiumBorder(),
                                  textStyle: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                child: Text(secondaryLabel!),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          flex: secondaryLabel != null ? 13 : 1,
                          child: _mainButton(),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const chipBorderColor = SheetStyle.chipBorder;

  Widget _mainButton() {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: FilledButton(
        onPressed: onSave,
        style: FilledButton.styleFrom(
          backgroundColor: SheetStyle.primary,
          elevation: 3,
          shadowColor: SheetStyle.primary.withValues(alpha: 0.45),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        child: Text(buttonLabel!),
      ),
    );
  }
}

/// Two or three choices as one switch: a white pill on a grey track.
class SheetSegment<T> extends StatelessWidget {
  final List<T> options;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelected;

  const SheetSegment({
    super.key,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFE1E8E3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final o in options)
            Expanded(
              child: Material(
                color: o == selected ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => onSelected(o),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      labelOf(o),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: o == selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: o == selected
                            ? SheetStyle.primary
                            : SheetStyle.labelColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Small green heading above a group of fields.
class SheetSection extends StatelessWidget {
  final String text;

  const SheetSection(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: SheetStyle.primary,
        ),
      ),
    );
  }
}

/// A row of single-choice chips: selected is solid green, others white.
class SheetChoiceChips<T> extends StatelessWidget {
  final List<T> options;
  final T? selected;
  final String Function(T) labelOf;
  final IconData? Function(T)? iconOf;

  /// null disables the chips.
  final ValueChanged<T>? onSelected;

  /// Greys out single options; null keeps every option tappable.
  final bool Function(T)? enabledOf;

  /// Fully rounded pills instead of rounded squares.
  final bool pill;

  const SheetChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.labelOf,
    this.iconOf,
    this.enabledOf,
    required this.onSelected,
    this.pill = false,
  });

  @override
  Widget build(BuildContext context) {
    final allEnabled = onSelected != null;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((option) {
        final isSelected = option == selected;
        final enabled = allEnabled && (enabledOf?.call(option) ?? true);
        final icon = iconOf?.call(option);
        final foreground = isSelected ? Colors.white : const Color(0xFF1D2420);

        return Opacity(
          opacity: enabled || isSelected ? 1 : 0.45,
          child: Material(
            color: isSelected ? SheetStyle.primary : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(pill ? 999 : 10),
              side: BorderSide(
                color: isSelected ? SheetStyle.primary : SheetStyle.chipBorder,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(pill ? 999 : 10),
              onTap: enabled ? () => onSelected!(option) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 16, color: foreground),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      labelOf(option),
                      style: TextStyle(
                        fontSize: 13,
                        color: foreground,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// White rounded box with a small label on top and the value below,
/// as in the mockups. Green outline while focused, red on error.
class SheetFieldBox extends StatelessWidget {
  final String label;
  final Widget child;
  final bool focused;
  final bool hasError;
  final VoidCallback? onTap;

  const SheetFieldBox({
    super.key,
    required this.label,
    required this.child,
    this.focused = false,
    this.hasError = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = hasError
        ? Colors.red.shade700
        : focused
        ? SheetStyle.primary
        : Colors.white;

    final box = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 1.2,
              color: hasError ? Colors.red.shade700 : SheetStyle.labelColor,
            ),
          ),
          const SizedBox(height: 4),
          DefaultTextStyle.merge(
            style: const TextStyle(
              fontSize: 15,
              height: 1.3,
              color: Color(0xFF1D2420),
            ),
            child: child,
          ),
        ],
      ),
    );

    if (onTap == null) return box;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: box,
      ),
    );
  }
}

/// Text input inside a [SheetFieldBox]. The error message shows under
/// the box.
class SheetTextField extends StatefulWidget {
  final String label;
  final TextEditingController controller;
  final String? hintText;
  final String? suffixText;
  final TextInputType? keyboardType;
  final FormFieldValidator<String>? validator;
  final int minLines;
  final int maxLines;
  final bool autofocus;
  final TextCapitalization textCapitalization;

  const SheetTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hintText,
    this.suffixText,
    this.keyboardType,
    this.validator,
    this.minLines = 1,
    this.maxLines = 1,
    this.autofocus = false,
    this.textCapitalization = TextCapitalization.none,
  });

  @override
  State<SheetTextField> createState() => _SheetTextFieldState();
}

class _SheetTextFieldState extends State<SheetTextField> {
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  /// Puts the unit ("kg", "%") after the input. Unlike the built-in
  /// suffix, it shows even before anything is typed.
  Widget _withUnit(Widget input) {
    final unit = widget.suffixText;
    if (unit == null) return input;

    return Row(
      children: [
        Expanded(child: input),
        const SizedBox(width: 6),
        Text(
          unit,
          style: const TextStyle(fontSize: 14, color: SheetStyle.labelColor),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      // Runs the caller's validator against the controller's text, so
      // the error can colour the whole box and sit under it.
      validator: (_) => widget.validator?.call(widget.controller.text),
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetFieldBox(
            label: widget.label,
            focused: _focusNode.hasFocus,
            hasError: field.hasError,
            onTap: _focusNode.requestFocus,
            child: _withUnit(
              TextField(
                controller: widget.controller,
                focusNode: _focusNode,
                autofocus: widget.autofocus,
                keyboardType: widget.keyboardType,
                textCapitalization: widget.textCapitalization,
                minLines: widget.minLines,
                maxLines: widget.maxLines,
                cursorColor: SheetStyle.primary,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.3,
                  color: Color(0xFF1D2420),
                ),
                onChanged: (_) {
                  // Clear a shown error as soon as the grower edits.
                  if (field.hasError) field.validate();
                },
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: widget.hintText,
                  hintStyle: const TextStyle(color: SheetStyle.hint),
                ),
              ),
            ),
          ),
          if (field.hasError)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Text(
                field.errorText!,
                style: TextStyle(color: Colors.red.shade700, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tappable box showing a value and an icon, e.g. a date.
class SheetTapField extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  const SheetTapField({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SheetFieldBox(
      label: label,
      onTap: onTap,
      child: Row(
        children: [
          Expanded(child: Text(value, overflow: TextOverflow.ellipsis)),
          Icon(icon, size: 18, color: SheetStyle.labelColor),
        ],
      ),
    );
  }
}

/// Dropdown inside a [SheetFieldBox].
class SheetDropdownField<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<T> options;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;

  const SheetDropdownField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.labelOf,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SheetFieldBox(
      label: label,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          isExpanded: true,
          borderRadius: BorderRadius.circular(12),
          dropdownColor: Colors.white,
          icon: const Icon(
            Icons.keyboard_arrow_down,
            size: 20,
            color: SheetStyle.labelColor,
          ),
          style: const TextStyle(
            fontSize: 15,
            height: 1.3,
            color: Color(0xFF1D2420),
          ),
          items: options
              .map(
                (option) => DropdownMenuItem(
                  value: option,
                  child: Text(labelOf(option), overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (option) {
            if (option != null) onChanged(option);
          },
        ),
      ),
    );
  }
}

/// Chips where several options can be on at once (e.g. Cash + UPI).
class SheetMultiChoiceChips<T> extends StatelessWidget {
  final List<T> options;
  final Set<T> selected;
  final String Function(T) labelOf;
  final ValueChanged<Set<T>> onChanged;

  const SheetMultiChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((option) {
        final isSelected = selected.contains(option);
        return Material(
          color: isSelected ? SheetStyle.primary : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: isSelected ? SheetStyle.primary : SheetStyle.chipBorder,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              final next = {...selected};
              isSelected ? next.remove(option) : next.add(option);
              onChanged(next);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Text(
                labelOf(option),
                style: TextStyle(
                  fontSize: 13,
                  color: isSelected ? Colors.white : const Color(0xFF1D2420),
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
