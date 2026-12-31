import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/models/imported_game.dart';

/// Vittorie, patte e sconfitte dell'utente.
class ResultCount {
  int wins = 0;
  int draws = 0;
  int losses = 0;

  ResultCount([Iterable<ImportedGame> games = const []]) {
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
  }

  int get total => wins + draws + losses;

  /// Punti ottenuti su quelli disponibili, da 0 a 1.
  double get score => total == 0 ? 0 : (wins + draws / 2) / total;
}

/// Una mossa giocata in una posizione, con le partite in cui compare.
class PlayedMove {
  final String san;
  final String nextKey;
  final List<ImportedGame> games;
  late final results = ResultCount(games);

  PlayedMove(this.san, this.nextKey, this.games);
}

/// Per ogni posizione, le partite che ci passano e le mosse giocate.
/// Una partita conta una volta sola anche se ripete la posizione.
class PositionIndex {
  final _games = <String, List<ImportedGame>>{};
  final _moves = <String, Map<String, PlayedMove>>{};

  PositionIndex(Iterable<ImportedGame> games) {
    for (final game in games) {
      final keys = positionsOf(game.moves);
      for (var i = 0; i < keys.length; i++) {
        _addOnce(_games.putIfAbsent(keys[i], () => []), game);
        if (i == game.moves.length) break;
        // La posizione d'arrivo identifica la mossa, comunque sia scritta
        final move = _moves
            .putIfAbsent(keys[i], () => {})
            .putIfAbsent(
              keys[i + 1],
              () => PlayedMove(game.moves[i], keys[i + 1], []),
            );
        _addOnce(move.games, game);
      }
    }
  }

  // Le partite arrivano una alla volta: basta guardare l'ultima aggiunta
  static void _addOnce(List<ImportedGame> list, ImportedGame game) {
    if (list.isEmpty || !identical(list.last, game)) list.add(game);
  }

  List<ImportedGame> gamesAt(String key) => _games[key] ?? const [];

  /// Mosse giocate nella posizione, dalla più frequente.
  List<PlayedMove> movesAt(String key) =>
      [...?_moves[key]?.values]
        ..sort((a, b) => b.games.length.compareTo(a.games.length));
}
