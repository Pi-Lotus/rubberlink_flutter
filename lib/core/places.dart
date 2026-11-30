/// State → District → Block → villages, for picking a place from lists.
/// Starting with the two main rubber states; more come later.
const Map<String, Map<String, Map<String, List<String>>>> places = {
  'Tripura': {
    'West Tripura': {
      'Jirania': ['Jirania', 'Ranirbazar', 'Champaknagar'],
      'Mohanpur': ['Mohanpur', 'Hezamara', 'Lefunga'],
      'Dukli': ['Dukli', 'Amtali'],
    },
    'Khowai': {
      'Khowai': ['Khowai', 'Tulashikhar'],
      'Teliamura': ['Teliamura', 'Kalyanpur'],
    },
    'Sepahijala': {
      'Bishalgarh': ['Bishalgarh', 'Charilam'],
      'Melaghar': ['Melaghar', 'Rudrasagar'],
    },
  },
  'Kerala': {
    'Kottayam': {
      'Pala': ['Pala', 'Bharananganam', 'Ramapuram'],
      'Kanjirappally': ['Kanjirappally', 'Erumely', 'Mundakayam'],
    },
    'Pathanamthitta': {
      'Ranni': ['Ranni', 'Vadasserikara', 'Perunad'],
    },
    'Ernakulam': {
      'Kothamangalam': ['Kothamangalam', 'Kuttampuzha'],
    },
  },
};

/// The four levels of a place, top first.
const placeLevels = ['State', 'District', 'Block', 'Village'];

/// The choices at [level] (0 = state … 3 = village) under the picks above
/// it in [picked]. Empty when a level above isn't picked yet.
List<String> placeOptions(int level, List<String?> picked) {
  if (level == 0) return places.keys.toList();
  final state = places[picked[0]];
  if (state == null) return const [];
  if (level == 1) return state.keys.toList();
  final district = state[picked[1]];
  if (district == null) return const [];
  if (level == 2) return district.keys.toList();
  return List.of(district[picked[2]] ?? const <String>[]);
}
