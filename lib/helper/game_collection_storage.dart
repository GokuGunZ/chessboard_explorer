import 'dart:convert';

import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:hive/hive.dart';

/// Archivio delle partite importate, separato da quello delle esplorazioni:
/// un riepilogo per raccolta e una box per le sue partite, divise per mese.
const gameCollectionsBox = 'gameCollections';

Future<Box<String>> _openBox() => Hive.openBox<String>(gameCollectionsBox);

/// Nome della box con le partite. Il punto non è ammesso nei nomi utente.
String gamesBox(GameCollection c) => [
  'games',
  c.username.toLowerCase(),
  if (!c.isSinglePlayer) c.opponent.toLowerCase(),
].join('.');

Future<Box<String>> _openGames(GameCollection c) =>
    Hive.openBox<String>(gamesBox(c));

Future<List<GameCollection>> loadGameCollections() async {
  final box = await _openBox();
  return [for (final value in box.values.toList()) await _read(value)]
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
}

Future<GameCollection?> loadGameCollection(String id) async {
  final value = (await _openBox()).get(id);
  return value == null ? null : _read(value);
}

Future<GameCollection> _read(String value) async {
  final json = jsonDecode(value) as Map<String, dynamic>;
  final collection = GameCollection.fromJson(json);
  final games = json['games'] as List?;
  return games == null
      ? collection
      : _splitByMonth(collection, games.map((g) => ImportedGame.fromJson(g)));
}

/// La prima versione teneva le partite dentro la raccolta: le divide per mese.
Future<GameCollection> _splitByMonth(
  GameCollection collection,
  Iterable<ImportedGame> games,
) async {
  final months = <String, List<ImportedGame>>{};
  for (final game in games) {
    final date = game.playedAt.toUtc();
    final month = '${date.year}/${date.month.toString().padLeft(2, '0')}';
    months.putIfAbsent(month, () => []).add(game);
  }
  var current = collection;
  for (final MapEntry(:key, :value) in months.entries) {
    current = current.withMonth(key, value, completed: false);
    await _saveGames(current, key, value);
  }
  await saveGameCollection(current);
  return current;
}

Future<void> saveGameCollection(GameCollection collection) async =>
    (await _openBox()).put(collection.id, jsonEncode(collection.toJson()));

/// Salva le partite di un mese e poi il riepilogo che le conta.
Future<void> saveMonth(
  GameCollection collection,
  String month,
  List<ImportedGame> games,
) async {
  await _saveGames(collection, month, games);
  await saveGameCollection(collection);
}

Future<void> _saveGames(
  GameCollection collection,
  String month,
  List<ImportedGame> games,
) async {
  final box = await _openGames(collection);
  if (games.isEmpty) return box.delete(month);
  await box.put(month, jsonEncode(games.map((g) => g.toJson()).toList()));
}

/// Partite della raccolta ancora in JSON, un elemento per mese: si leggono
/// con [decodeGames], fuori dal thread dell'interfaccia.
Future<List<String>> loadRawGames(GameCollection collection) async =>
    (await _openGames(collection)).values.toList();

/// Partite dalla più recente, senza ripetizioni.
List<ImportedGame> decodeGames(List<String> months) => {
  for (final month in months)
    for (final json in jsonDecode(month) as List)
      json['url'] as String: ImportedGame.fromJson(json),
}.values.toList()..sort((a, b) => b.playedAt.compareTo(a.playedAt));

Future<void> deleteGameCollection(GameCollection collection) async {
  await (await _openBox()).delete(collection.id);
  await (await _openGames(collection)).clear();
}
