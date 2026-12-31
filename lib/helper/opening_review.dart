import 'package:chessboard_explorer/helper/opening_theory.dart';
import 'package:chessboard_explorer/helper/position_evaluator.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/helper/studied_games.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:chessboard_explorer/models/opening_book.dart';

/// Si controllano solo le prime 15 mosse: è lo studio delle aperture.
const reviewedPlies = 30;

/// Una mossa del giocatore studiato in una posizione, con le sue partite.
class PlayerMove {
  final String key; // posizione prima della mossa
  final String? nextKey; // serve solo per valutare la mossa
  final String san;
  final List<String> line; // le mosse che portano alla posizione
  final List<ImportedGame> games = [];
  late final results = ResultCount.of(games);

  PlayerMove({
    required this.key,
    this.nextKey,
    required this.san,
    required this.line,
  });

  bool get byWhite => line.length.isEven;

  /// "3...h6"
  String get label => numbered(san);

  /// Un'altra mossa nella stessa posizione, numerata.
  String numbered(String other) => movesAfter([...line, other], line);
}

/// Dove le partite escono dalle linee note.
class TheoryExits {
  final List<PlayerMove> moves; // solo quelle del giocatore studiato
  final int byPlayer;
  final int byOpponent;

  /// Partite arrivate dove l'elenco non prosegue, o finite prima di uscirne.
  final int followed;

  const TheoryExits(this.moves, this.byPlayer, this.byOpponent, this.followed);
}

Iterable<(PositionIndex, bool, Set<ImportedGame>)> _parts(
  StudiedGames studied,
  Opening? opening,
  Iterable<bool> colors,
) sync* {
  for (final asWhite in colors) {
    final index = studied.index(asWhite: asWhite);
    yield (
      index,
      asWhite,
      Set<ImportedGame>.identity()..addAll(
        opening == null
            ? index.games
            : studied.gamesIn(opening, asWhite: asWhite),
      ),
    );
  }
}

/// Conta l'ultima posizione nota di ogni partita: chi ci torna con un altro
/// ordine di mosse non è uscito dalle linee note.
TheoryExits findTheoryExits(
  StudiedGames studied,
  OpeningTheory theory, {
  Opening? opening,
  required Iterable<bool> colors,
}) {
  final moves = <(String, String), PlayerMove>{};
  var byPlayer = 0, byOpponent = 0, followed = 0;
  for (final (index, asWhite, games) in _parts(studied, opening, colors)) {
    final last = Map<ImportedGame, (int, String)>.identity();
    for (final key in theory.positions) {
      for (final (game, ply) in index.arrivalsAt(key)) {
        if (games.contains(game) && ply >= (last[game]?.$1 ?? 0)) {
          last[game] = (ply, key);
        }
      }
    }
    for (final game in index.games) {
      final known = last[game];
      if (known == null) continue;
      final (ply, key) = known;
      if (ply == game.moves.length || theory.movesAt(key).isEmpty) {
        followed++;
      } else if (ply.isEven != asWhite) {
        byOpponent++;
      } else {
        byPlayer++;
        final san = game.moves[ply];
        moves
            .putIfAbsent(
              (key, san),
              () => PlayerMove(
                key: key,
                san: san,
                line: game.moves.sublist(0, ply),
              ),
            )
            .games
            .add(game);
      }
    }
  }
  final sorted = moves.values.toList()
    ..sort((a, b) {
      final byGames = b.games.length.compareTo(a.games.length);
      return byGames != 0
          ? byGames
          : a.results.score.compareTo(b.results.score);
    });
  return TheoryExits(sorted, byPlayer, byOpponent, followed);
}

/// Le mosse del giocatore raccolte per posizione, dalle posizioni più
/// frequenti: sono quelle che conviene controllare per prime.
List<List<PlayerMove>> movesToReview(
  StudiedGames studied, {
  Opening? opening,
  required Iterable<bool> colors,
}) {
  final found = <(int, List<PlayerMove>)>[];
  for (final (index, asWhite, games) in _parts(studied, opening, colors)) {
    for (final key in index.positions) {
      if ((key.split(' ')[1] == 'w') != asWhite) continue;
      List<String>? line;
      for (final (game, ply) in index.arrivalsAt(key)) {
        if (ply < reviewedPlies && games.contains(game)) {
          line = game.moves.sublist(0, ply);
          break;
        }
      }
      if (line == null) continue;
      final moves = <PlayerMove>[];
      var total = 0;
      for (final played in index.movesAt(key)) {
        final chosen = played.games.where(games.contains).toList();
        if (chosen.isEmpty) continue;
        total += chosen.length;
        moves.add(
          PlayerMove(
            key: key,
            nextKey: played.nextKey,
            san: played.san,
            line: line,
          )..games.addAll(chosen),
        );
      }
      if (moves.isNotEmpty) found.add((total, moves));
    }
  }
  found.sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final (_, moves) in found) moves];
}

/// Quanto una mossa peggiora la posizione rispetto alla migliore.
class JudgedMove {
  final PlayerMove move;
  final int loss; // centesimi di pedone
  final String bestUci;

  const JudgedMove(this.move, this.loss, this.bestUci);

  String get severity => switch (loss) {
    >= 200 => 'Errore grave',
    >= 100 => 'Errore',
    _ => 'Imprecisione',
  };

  bool get isMistake => loss >= 50;

  /// Peso nell'elenco: conta sia quanto costa sia quante volte capita.
  int get cost => loss.clamp(0, 300) * move.games.length;
}

/// Giudica le mosse giocate in una posizione. [evaluate] restituisce null
/// quando la valutazione non si può ancora chiedere: quelle mosse restano
/// nel conto di [waiting]. Senza valutazione di Lichess vanno in [unknown].
Future<({List<JudgedMove> judged, int unknown, int waiting})> judgeMoves(
  List<PlayerMove> moves,
  Future<Evaluation?> Function(String key) evaluate,
) async {
  final before = await evaluate(moves.first.key);
  if (before == null) {
    return (judged: <JudgedMove>[], unknown: 0, waiting: moves.length);
  }
  final best = before.score;
  if (best == null) {
    return (judged: <JudgedMove>[], unknown: moves.length, waiting: 0);
  }
  final judged = <JudgedMove>[];
  var unknown = 0, waiting = 0;
  for (final move in moves) {
    final uci = uciBetween(move.key, move.nextKey!);
    var score = uci == null ? null : before.scoreOf(uci);
    if (score == null) {
      // Non è fra le migliori: serve la valutazione della posizione dopo
      final after = await evaluate(move.nextKey!);
      if (after == null) {
        waiting++;
        continue;
      }
      score = after.score;
    }
    if (score == null) {
      unknown++;
      continue;
    }
    final loss = move.byWhite ? best - score : score - best;
    judged.add(JudgedMove(move, loss < 0 ? 0 : loss, before.lines.first.uci));
  }
  return (judged: judged, unknown: unknown, waiting: waiting);
}
