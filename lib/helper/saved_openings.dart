import 'package:hive/hive.dart';

/// Aperture salvate dall'utente, per nome, e giocatore scelto nella sezione.
const savedOpeningsBox = 'savedOpenings';
const openingPreferencesBox = 'openingPreferences';

Future<Set<String>> loadSavedOpenings() async =>
    (await Hive.openBox<String>(savedOpeningsBox)).values.toSet();

Future<void> setOpeningSaved(String name, bool saved) async {
  final box = await Hive.openBox<String>(savedOpeningsBox);
  // Hive ammette solo chiavi ASCII e alcuni nomi hanno accenti: si usa il valore
  final keys = [
    for (final key in box.keys)
      if (box.get(key) == name) key,
  ];
  if (!saved) {
    await box.deleteAll(keys);
  } else if (keys.isEmpty) {
    await box.add(name);
  }
}

Future<String?> loadOpeningsPlayer() async =>
    (await Hive.openBox<String>(openingPreferencesBox)).get('player');

Future<void> saveOpeningsPlayer(String username) async =>
    (await Hive.openBox<String>(openingPreferencesBox)).put('player', username);
