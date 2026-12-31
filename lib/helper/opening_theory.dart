import 'package:chess/chess.dart' as ch;
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:flutter/foundation.dart';

/// Le posizioni attraversate dalle linee dell'elenco e le mosse con cui
/// proseguono, qualunque sia l'ordine con cui ci si arriva.
class OpeningTheory {
  // Per ogni posizione, quante linee dell'elenco proseguono con ogni mossa
  final Map<String, Map<String, int>> _next;

  const OpeningTheory._(this._next);

  static Future<OpeningTheory>? _loading;

  static Future<OpeningTheory> load(OpeningBook book) => _loading ??= () async {
    try {
      return OpeningTheory._(await compute(_build, book.lines.toList()));
    } catch (_) {
      _loading = null; // un errore non deve restare per tutta la sessione
      rethrow;
    }
  }();

  factory OpeningTheory.of(Iterable<List<String>> lines) =>
      OpeningTheory._(_build(lines.toList()));

  Iterable<String> get positions => _next.keys;

  /// Le mosse note, prima quelle su cui l'elenco ha più linee.
  List<String> movesAt(String key) {
    final moves = _next[key]?.entries.toList() ?? [];
    moves.sort((a, b) => b.value.compareTo(a.value));
    return [for (final move in moves) move.key];
  }

  static Map<String, Map<String, int>> _build(List<List<String>> lines) {
    final sorted = [...lines]
      ..sort((a, b) => a.join(' ').compareTo(b.join(' ')));
    final next = <String, Map<String, int>>{initialPositionKey: {}};
    // In ordine alfabetico ogni linea riparte dal tratto comune alla precedente
    final game = ch.Chess();
    final keys = [initialPositionKey];
    var previous = const <String>[];
    for (final line in sorted) {
      var common = 0;
      while (common < line.length &&
          common < previous.length &&
          line[common] == previous[common]) {
        common++;
      }
      for (; keys.length > common + 1; keys.removeLast()) {
        game.undo_move();
      }
      for (var i = common; i < line.length; i++) {
        if (!playSan(game, line[i])) {
          throw FormatException('Mossa non valida', line[i]);
        }
        keys.add(positionKey(game.fen));
        next.putIfAbsent(keys.last, () => {});
      }
      for (var i = 0; i < line.length; i++) {
        next[keys[i]]!.update(line[i], (n) => n + 1, ifAbsent: () => 1);
      }
      previous = line;
    }
    return next;
  }
}
