import 'dart:convert';

import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:hive/hive.dart';

/// Archivio delle partite importate, separato da quello delle esplorazioni.
const gameCollectionsBox = 'gameCollections';

Future<Box<String>> _openBox() => Hive.openBox<String>(gameCollectionsBox);

Future<List<GameCollection>> loadGameCollections() async {
  final box = await _openBox();
  return box.values.map((v) => GameCollection.fromJson(jsonDecode(v))).toList()
    ..sort(
      (a, b) => a.opponent.toLowerCase().compareTo(b.opponent.toLowerCase()),
    );
}

Future<GameCollection?> loadGameCollection(String id) async {
  final value = (await _openBox()).get(id);
  return value == null ? null : GameCollection.fromJson(jsonDecode(value));
}

Future<void> saveGameCollection(GameCollection collection) async =>
    (await _openBox()).put(collection.id, jsonEncode(collection.toJson()));

Future<void> deleteGameCollection(String id) async =>
    (await _openBox()).delete(id);
