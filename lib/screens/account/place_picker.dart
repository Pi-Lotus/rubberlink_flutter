import 'package:flutter/material.dart';

import '../../core/places.dart';
import '../../widgets/sheet_widgets.dart';

/// State → District → Block → Village, each picked from a searchable list.
/// A level is greyed out until the one above it is picked; changing a
/// level clears the ones below.
class PlacePicker extends StatelessWidget {
  final List<String?> place;
  final ValueChanged<List<String?>> onChanged;

  const PlacePicker({super.key, required this.place, required this.onChanged});

  Future<void> _pick(BuildContext context, int level) async {
    final options = placeOptions(level, place);
    final picked = await showRubberSheet<String>(
      context,
      _PlaceList(title: placeLevels[level], options: options),
    );
    if (picked == null) return;
    onChanged([
      for (var i = 0; i < 4; i++)
        i < level
            ? place[i]
            : i == level
            ? picked
            : null,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < 4; i++)
          () {
            final enabled = i == 0 || place[i - 1] != null;
            final value = place[i];
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Opacity(
                opacity: enabled ? 1 : 0.55,
                child: Material(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0xFFE5EAE6)),
                  ),
                  child: InkWell(
                    key: Key('place-$i'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: enabled ? () => _pick(context, i) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: const Color(0xFFE3EEE7),
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: SheetStyle.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  placeLevels[i],
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: SheetStyle.labelColor,
                                  ),
                                ),
                                Text(
                                  value ??
                                      (enabled
                                          ? 'Pick ${placeLevels[i].toLowerCase()}'
                                          : 'Pick ${placeLevels[i - 1].toLowerCase()} first'),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: value == null
                                        ? FontWeight.w400
                                        : FontWeight.w700,
                                    color: value == null
                                        ? const Color(0xFF8A948D)
                                        : const Color(0xFF1D2420),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.expand_more,
                            color: SheetStyle.labelColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }(),
      ],
    );
  }
}

/// A searchable list of places; returns the one tapped.
class _PlaceList extends StatefulWidget {
  final String title;
  final List<String> options;

  const _PlaceList({required this.title, required this.options});

  @override
  State<_PlaceList> createState() => _PlaceListState();
}

class _PlaceListState extends State<_PlaceList> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final shown = widget.options
        .where((o) => o.toLowerCase().contains(query.trim().toLowerCase()))
        .toList();
    return SheetLayout(
      title: 'Pick ${widget.title.toLowerCase()}',
      children: [
        TextField(
          key: const Key('place-search'),
          onChanged: (v) => setState(() => query = v),
          decoration: InputDecoration(
            hintText: 'Search ${widget.title.toLowerCase()}…',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE5EAE6)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          const Padding(
            padding: EdgeInsets.all(14),
            child: Text(
              'No match. Check the spelling.',
              style: TextStyle(color: SheetStyle.labelColor),
            ),
          ),
        for (final o in shown)
          ListTile(
            title: Text(o),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pop(context, o),
          ),
      ],
    );
  }
}
