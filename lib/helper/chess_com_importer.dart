import 'dart:async';
import 'dart:convert';

import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Errore da mostrare all'utente così com'è.
class ImportException implements Exception {
  final String message;
  const ImportException(this.message);

  @override
  String toString() => message;
}

/// Scarica le partite dall'API pubblica di Chess.com.
///
/// L'API non filtra per avversario: si leggono i mesi del giocatore, uno alla
/// volta come chiede Chess.com, e si tengono solo le partite cercate.
class ChessComImporter {
  // Senza un nome riconoscibile Chess.com rifiuta le richieste
  static const _userAgent = 'chess-games-importer/1.0';

  final http.Client client;
  final Duration retryDelay;
  final DateTime Function() now;

  ChessComImporter({
    http.Client? client,
    this.retryDelay = const Duration(seconds: 10),
    this.now = DateTime.now,
  }) : client = client ?? http.Client();

  static bool isValidUsername(String name) =>
      RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(name);

  /// Legge i mesi di [collection] non ancora completi.
  ///
  /// [onMonth] riceve le partite di ogni mese e la raccolta aggiornata:
  /// salvandole, un'importazione interrotta riprende da dov'era.
  /// Se restituisce false ci si ferma.
  Future<GameCollection> sync(
    GameCollection collection, {
    required Future<bool> Function(
      GameCollection partial,
      String month,
      List<ImportedGame> games,
      int done,
      int total,
    )
    onMonth,
  }) async {
    final path = '/pub/player/${collection.username.toLowerCase()}/games';
    final archives = await _get('$path/archives');
    if (archives == null) {
      throw ImportException(
        "Utente '${collection.username}' non trovato su Chess.com",
      );
    }
    final months =
        (jsonDecode(archives)['archives'] as List)
            .map((url) => RegExp(r'\d{4}/\d{2}$').stringMatch(url as String))
            .whereType<String>()
            .where((m) => !collection.completedMonths.contains(m))
            .where((m) => m.compareTo(collection.fromMonth ?? '') >= 0)
            .toList()
          ..sort((a, b) => b.compareTo(a)); // prima i più recenti

    var current = collection;
    for (var i = 0; i < months.length; i++) {
      final body = await _get('$path/${months[i]}');
      final found = body == null
          ? const <ImportedGame>[]
          : await compute(parseMonth, (
              body: body,
              username: collection.username,
              opponent: collection.opponent,
            ));
      current = current.withMonth(
        months[i],
        found,
        completed: _isClosed(months[i]),
      );
      if (!await onMonth(current, months[i], found, i + 1, months.length)) {
        return current;
      }
    }
    return current.synced(now());
  }

  /// Mese da cui partire per avere gli ultimi [count] mesi.
  String monthsAgo(int count) {
    final start = DateTime.utc(now().year, now().month - count + 1);
    return '${start.year}/${start.month.toString().padLeft(2, '0')}';
  }

  /// Un mese è definitivo quando è finito da due giorni: i dati di Chess.com
  /// possono arrivare con un giorno di ritardo.
  bool _isClosed(String month) {
    final parts = month.split('/').map(int.parse).toList();
    return now().toUtc().isAfter(DateTime.utc(parts[0], parts[1] + 1, 3));
  }

  /// Corpo della risposta, o null se la risorsa non esiste.
  Future<String?> _get(String path) async {
    for (var attempt = 1; ; attempt++) {
      final http.Response response;
      try {
        response = await client
            .get(
              Uri.https('api.chess.com', path),
              // Nel browser l'intestazione è riservata: la mette lui
              headers: kIsWeb ? null : {'User-Agent': _userAgent},
            )
            .timeout(const Duration(seconds: 45));
      } on TimeoutException {
        throw const ImportException(
          'Chess.com non risponde, riprova più tardi',
        );
      } on http.ClientException {
        throw const ImportException(
          'Connessione non riuscita: controlla la rete e riprova',
        );
      }
      switch (response.statusCode) {
        case 200:
          return utf8.decode(response.bodyBytes);
        case 404 || 410:
          return null;
        case 429 when attempt < 4:
          await Future.delayed(retryDelay * attempt);
        case final code:
          throw ImportException('Chess.com ha rifiutato la richiesta ($code)');
      }
    }
  }
}

/// Estrae da un mese di Chess.com le partite di [username] contro [opponent],
/// o contro chiunque se è vuoto.
/// Scarta varianti, posizioni di partenza diverse e partite illeggibili.
List<ImportedGame> parseMonth(
  ({String body, String username, String opponent}) input,
) {
  final user = input.username.toLowerCase();
  final opponent = input.opponent.toLowerCase();
  final games = <ImportedGame>[];

  for (final json in jsonDecode(input.body)['games'] as List) {
    final white = json['white'], black = json['black'];
    final whiteName = (white['username'] as String).toLowerCase();
    final blackName = (black['username'] as String).toLowerCase();
    final userIsWhite = whiteName == user;
    final otherName = userIsWhite ? blackName : whiteName;
    if (!userIsWhite && blackName != user) continue;
    if (opponent.isNotEmpty && otherName != opponent) continue;
    if (json['rules'] != 'chess' || json['pgn'] == null) continue;

    final setup = json['initial_setup'] as String? ?? '';
    if (setup.isNotEmpty && positionKey(setup) != initialPositionKey) continue;

    final moves = movesFromPgn(json['pgn']);
    try {
      positionsOf(moves);
    } on FormatException catch (e) {
      debugPrint('Partita saltata ${json['url']}: $e');
      continue;
    }

    final me = userIsWhite ? white : black;
    final other = userIsWhite ? black : white;
    games.add(
      ImportedGame(
        url: json['url'],
        playedAt: DateTime.fromMillisecondsSinceEpoch(json['end_time'] * 1000),
        userIsWhite: userIsWhite,
        result: me['result'] == 'win'
            ? GameResult.win
            : other['result'] == 'win'
            ? GameResult.loss
            : GameResult.draw,
        opponent: other['username'],
        userRating: me['rating'],
        opponentRating: other['rating'],
        timeClass: json['time_class'] ?? '',
        opening: openingName(json['eco'] ?? ''),
        moves: moves,
      ),
    );
  }
  return games;
}

/// Nome dell'apertura dal suo indirizzo: ".../Vienna-Game-3...g6" → "Vienna Game".
String openingName(String url) => url
    .split('/')
    .last
    .split(RegExp(r'\.{2,}|-\d+\.'))
    .first
    .replaceAll('-', ' ');
