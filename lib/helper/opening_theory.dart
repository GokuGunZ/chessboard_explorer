import 'package:chess/chess.dart' as ch;
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:flutter/foundation.dart';

typedef _Theory = ({
  Map<String, Map<String, int>> next,
  Map<String, List<(int, int)>> passing,
});

/// Le posizioni attraversate dalle linee dell'elenco e le mosse con cui
/// proseguono, qualunque sia l'ordine con cui ci si arriva.
class OpeningTheory {
  // Per ogni posizione, quante linee dell'elenco proseguono con ogni mossa
  final Map<String, Map<String, int>> _next;

  // Per ogni posizione, quali linee ci passano e dopo quante semimosse
  final Map<String, List<(int, int)>> _passing;

  OpeningTheory._(_Theory theory)
    : _next = theory.next,
      _passing = theory.passing;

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

  /// Le linee dell'elenco, per indice, che passano da una posizione e la
  /// semimossa a cui ci arrivano.
  List<(int, int)> passing(String key) => _passing[key] ?? const [];

  Iterable<String> get positions => _next.keys;

  /// Le mosse note, prima quelle su cui l'elenco ha più linee.
  List<String> movesAt(String key) {
    final moves = _next[key]?.entries.toList() ?? [];
    moves.sort((a, b) => b.value.compareTo(a.value));
    return [for (final move in moves) move.key];
  }

  static _Theory _build(List<List<String>> lines) {
    final names = [for (final line in lines) line.join(' ')];
    final sorted = [for (var i = 0; i < lines.length; i++) i]
      ..sort((a, b) => names[a].compareTo(names[b]));
    final passing = <String, List<(int, int)>>{};
    final next = <String, Map<String, int>>{initialPositionKey: {}};
    // In ordine alfabetico ogni linea riparte dal tratto comune alla precedente
    final game = ch.Chess();
    final keys = [initialPositionKey];
    var previous = const <String>[];
    for (final index in sorted) {
      final line = lines[index];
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
      for (var i = 0; i <= line.length; i++) {
        passing.putIfAbsent(keys[i], () => []).add((index, i));
      }
      for (var i = 0; i < line.length; i++) {
        next[keys[i]]!.update(line[i], (n) => n + 1, ifAbsent: () => 1);
      }
      previous = line;
    }
    return (next: next, passing: passing);
  }
}
