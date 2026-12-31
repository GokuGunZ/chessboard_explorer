import 'dart:math';

import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/models/imported_game.dart';

/// Vittorie, patte e sconfitte del giocatore studiato.
class ResultCount {
  final int wins;
  final int draws;
  final int losses;

  const ResultCount(this.wins, this.draws, this.losses);

  factory ResultCount.of(Iterable<ImportedGame> games) {
    var wins = 0, draws = 0, losses = 0;
    for (final game in games) {
      switch (game.result) {
        case GameResult.win:
          wins++;
        case GameResult.draw:
          draws++;
        case GameResult.loss:
          losses++;
      }
    }
    return ResultCount(wins, draws, losses);
  }

  int get total => wins + draws + losses;

  /// Punti ottenuti su quelli disponibili, da 0 a 1.
  double get score => total == 0 ? 0 : (wins + draws / 2) / total;

  /// Punteggio avvicinato ad [average] quando le partite sono poche: una sola
  /// vittoria non deve superare venti partite andate bene.
  double weightedScore(double average) =>
      (wins + draws / 2 + 5 * average) / (total + 5);
}

/// Una mossa giocata in una posizione, con le partite in cui compare.
class PlayedMove {
  final String san;
  final String nextKey;
  final List<ImportedGame> games = [];
  late final results = ResultCount.of(games);

  PlayedMove(this.san, this.nextKey);
}

/// Un ordine di mosse che porta a una posizione.
class MoveOrder {
  final List<String> moves;
  final List<ImportedGame> games = [];
  late final results = ResultCount.of(games);

  MoveOrder(this.moves);
}

/// Un passo di un percorso: la mossa e la posizione che ne risulta.
typedef LineStep = ({String san, String key});

class _Position {
  final games = <ImportedGame>[];
  final plies = <int>[]; // semimossa a cui ogni partita ci arriva
  final moves = <String, PlayedMove>{};
}

/// Per ogni posizione, le partite che ci passano e le mosse giocate, qualunque
/// sia l'ordine di mosse con cui ci si arriva.
/// Una partita conta una volta sola anche se ripete la posizione.
class PositionIndex {
  final List<ImportedGame> games;

  /// Semimosse considerate per partita: con molte partite basta l'apertura.
  final int? maxPlies;

  final _positions = <String, _Position>{};

  PositionIndex(Iterable<ImportedGame> games, {this.maxPlies})
    : games = games.toList() {
    for (final game in this.games) {
      final length = min(game.moves.length, maxPlies ?? game.moves.length);
      final keys = positionsOf(game.moves.sublist(0, length));
      for (var i = 0; i < keys.length; i++) {
        final position = _positions.putIfAbsent(keys[i], _Position.new);
        // Le partite arrivano una alla volta: basta guardare l'ultima aggiunta
        if (position.games.isEmpty || !identical(position.games.last, game)) {
          position.games.add(game);
          position.plies.add(i);
        }
        if (i == length) break;
        // La posizione d'arrivo identifica la mossa, comunque sia scritta
        final move = position.moves.putIfAbsent(
          keys[i + 1],
          () => PlayedMove(game.moves[i], keys[i + 1]),
        );
        if (move.games.isEmpty || !identical(move.games.last, game)) {
          move.games.add(game);
        }
      }
    }
  }

  /// Le posizioni incontrate in almeno una partita.
  Iterable<String> get positions => _positions.keys;

  List<ImportedGame> gamesAt(String key) => _positions[key]?.games ?? const [];

  /// Le partite che passano dalla posizione, con la semimossa a cui ci arrivano.
  Iterable<(ImportedGame, int)> arrivalsAt(String key) sync* {
    final position = _positions[key];
    if (position == null) return;
    for (var i = 0; i < position.games.length; i++) {
      yield (position.games[i], position.plies[i]);
    }
  }

  /// Mosse giocate nella posizione, dalla più frequente.
  List<PlayedMove> movesAt(String key) =>
      [...?_positions[key]?.moves.values]
        ..sort((a, b) => b.games.length.compareTo(a.games.length));

  /// Ordini di mosse con cui si è arrivati alla posizione, dal più frequente.
  List<MoveOrder> ordersTo(String key) {
    final position = _positions[key];
    if (position == null) return const [];
    final orders = <String, MoveOrder>{};
    for (var i = 0; i < position.games.length; i++) {
      final game = position.games[i];
      final moves = game.moves.sublist(0, position.plies[i]);
      orders
          .putIfAbsent(moves.join(' '), () => MoveOrder(moves))
          .games
          .add(game);
    }
    return orders.values.toList()
      ..sort((a, b) => b.games.length.compareTo(a.games.length));
  }
}
