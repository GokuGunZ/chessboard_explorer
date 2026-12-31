import 'dart:async';
import 'dart:convert';

import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/models/noted_game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;

const notedGamesBox = 'notedGames';

List<NotedGame> parseNotedGames(String json) => [
  for (final game in jsonDecode(json)['games']) NotedGame.fromJson(game),
];

Future<List<NotedGame>> loadNotedGames() async =>
    parseNotedGames(await rootBundle.loadString('assets/openings/games.json'));

/// Le partite aggiunte dall'utente, per chiave.
Future<Map<dynamic, NotedGame>> loadAddedGames() async {
  final box = await Hive.openBox<String>(notedGamesBox);
  return {
    for (final key in box.keys)
      key: NotedGame.fromJson(jsonDecode(box.get(key)!)),
  };
}

/// Restituisce false se la partita c'era già.
Future<bool> addNotedGame(NotedGame game) async {
  final moves = game.moves.join(' ');
  final known = (await loadAddedGames()).values;
  if (known.any((g) => g.moves.join(' ') == moves)) return false;
  await Hive.box<String>(notedGamesBox).add(jsonEncode(game.toJson()));
  return true;
}

Future<void> removeNotedGame(dynamic key) async =>
    (await Hive.openBox<String>(notedGamesBox)).delete(key);

/// Una partita dell'archivio dei maestri, ancora senza le mosse.
typedef MasterGame = ({
  String id,
  String white,
  String black,
  int year,
  String result,
});

/// Errore da mostrare all'utente così com'è.
class MasterGamesException implements Exception {
  final String message;
  const MasterGamesException(this.message);

  @override
  String toString() => message;
}

/// Cerca nell'archivio dei maestri di Lichess.
class MasterGames {
  static const _host = 'explorer.lichess.ovh';

  final http.Client client;

  MasterGames({http.Client? client}) : client = client ?? http.Client();

  Future<List<MasterGame>> at(String key) async {
    final body = await _get('/masters', {
      'fen': fenFromKey(key),
      'moves': '0',
      'topGames': '15',
    });
    return [
      for (final game in jsonDecode(body)['topGames'] as List)
        (
          id: game['id'] as String,
          white: game['white']['name'] as String,
          black: game['black']['name'] as String,
          year: game['year'] as int,
          result: switch (game['winner']) {
            'white' => '1-0',
            'black' => '0-1',
            _ => '1/2-1/2',
          },
        ),
    ];
  }

  Future<NotedGame> load(MasterGame game) async => NotedGame.fromPgn(
    await _get('/masters/pgn/${game.id}'),
    source: 'https://lichess.org/${game.id}',
  );

  Future<String> _get(String path, [Map<String, String>? query]) async {
    final http.Response response;
    try {
      response = await client
          .get(
            Uri.https(_host, path, query),
            // Nel browser l'intestazione è riservata: la mette lui
            headers: kIsWeb ? null : {'User-Agent': 'chess-games-importer/1.0'},
          )
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const MasterGamesException(
        'Lichess non risponde, riprova più tardi',
      );
    } on http.ClientException {
      throw const MasterGamesException(
        'Connessione non riuscita: controlla la rete e riprova',
      );
    }
    return switch (response.statusCode) {
      200 => utf8.decode(response.bodyBytes),
      429 => throw const MasterGamesException(
        'Lichess chiede di rallentare: riprova tra qualche minuto',
      ),
      401 || 403 => throw const MasterGamesException(
        'L\'archivio dei maestri non è disponibile in questo momento',
      ),
      final code => throw MasterGamesException('Lichess ha risposto $code'),
    };
  }
}
