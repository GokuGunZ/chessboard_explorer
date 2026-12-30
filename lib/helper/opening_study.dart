import 'dart:math';

import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/models/imported_game.dart';

/// Famiglia di un'apertura: "Sicilian Defense Alapin Variation" →
/// "Sicilian Defense".
String openingFamily(String opening) {
  final name = opening.replaceFirst(RegExp(r'^(Closed|Open) '), '');
  final match = RegExp(
    r'^.*?\b(Defense|Opening|Game|Gambit|Attack|System)\b',
  ).firstMatch(name);
  return match?[0] ?? (name.isEmpty ? 'Senza nome' : name);
}

/// Il nome più frequente fra le partite.
String commonOpening(Iterable<ImportedGame> games) {
  final counts = <String, int>{};
  for (final game in games) {
    if (game.opening.isEmpty) continue;
    counts[game.opening] = (counts[game.opening] ?? 0) + 1;
  }
  if (counts.isEmpty) return '';
  return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

/// Un filone: la posizione fino a cui più partite restano insieme.
class OpeningLine {
  final List<LineStep> path;
  final List<ImportedGame> games;
  late final results = ResultCount.of(games);
  late final name = commonOpening(games);

  OpeningLine(this.path, this.games);
}

/// Le partite di una famiglia di aperture.
class OpeningFamily {
  final String name;
  final PositionIndex index;
  final List<ImportedGame> games = [];
  late final results = ResultCount.of(games);
  late final lines = _findLines();

  OpeningFamily(this.name, this.index);

  /// Segue le mosse finché almeno un decimo delle partite resta insieme.
  /// Una posizione raggiunta per strade diverse compare una volta sola.
  List<OpeningLine> _findLines() {
    final family = Set.of(games);
    final threshold = max(min(2, games.length), (games.length / 10).ceil());
    final seen = <String>{};
    final lines = <OpeningLine>[];

    void follow(String key, List<LineStep> path) {
      if (!seen.add(key)) return;
      var continues = false;
      for (final move in path.length < 30 ? index.movesAt(key) : const []) {
        if (move.games.where(family.contains).length < threshold) continue;
        continues = true;
        follow(move.nextKey, [...path, (san: move.san, key: move.nextKey)]);
      }
      if (!continues && path.isNotEmpty) {
        lines.add(
          OpeningLine(path, index.gamesAt(key).where(family.contains).toList()),
        );
      }
    }

    follow(initialPositionKey, const []);
    return lines;
  }
}

List<OpeningFamily> openingFamilies(PositionIndex index) {
  final families = <String, OpeningFamily>{};
  for (final game in index.games) {
    final name = openingFamily(game.opening);
    families
        .putIfAbsent(name, () => OpeningFamily(name, index))
        .games
        .add(game);
  }
  return families.values.toList();
}

enum OpeningSort { mostPlayed, best, worst }

/// Ordina per numero di partite o per risultato rispetto alla media.
List<T> sortOpenings<T>(
  List<T> items,
  ResultCount Function(T) results,
  OpeningSort sort,
  double average,
) {
  double value(T item) => switch (sort) {
    OpeningSort.mostPlayed => results(item).total.toDouble(),
    OpeningSort.best => results(item).weightedScore(average),
    OpeningSort.worst => -results(item).weightedScore(average),
  };
  return [...items]..sort((a, b) => value(b).compareTo(value(a)));
}

/// Una posizione nel grafo dei filoni.
class GraphNode {
  final String key;
  final int level;
  final ResultCount results; // tutte le partite che ci passano
  final List<GraphEdge> incoming = [];
  double row = 0;

  GraphNode(this.key, this.level, this.results);

  /// Percorso più giocato dalla posizione di partenza del grafo.
  List<LineStep> get path {
    if (incoming.isEmpty) return const [];
    final edge = incoming.reduce(
      (a, b) => b.move.games.length > a.move.games.length ? b : a,
    );
    return [...edge.from.path, (san: edge.move.san, key: key)];
  }
}

class GraphEdge {
  final GraphNode from;
  final PlayedMove move;

  GraphEdge(this.from, this.move);
}

/// Le continuazioni più giocate da [start], un livello per mossa. Le strade
/// che portano alla stessa posizione si ricongiungono in un solo nodo.
List<List<GraphNode>> buildLineGraph(
  PositionIndex index,
  String start, {
  int depth = 6,
  int maxPerLevel = 6,
}) {
  GraphNode node(String key, int level) =>
      GraphNode(key, level, ResultCount.of(index.gamesAt(key)));
  final root = node(start, 0);
  final threshold = max(
    min(2, root.results.total),
    (root.results.total / 25).ceil(),
  );
  final levels = [
    [root],
  ];
  final placed = {start};

  while (levels.length <= depth) {
    final next = <String, GraphNode>{};
    for (final from in levels.last) {
      for (final move in index.movesAt(from.key)) {
        if (move.games.length < threshold || placed.contains(move.nextKey)) {
          continue;
        }
        next
            .putIfAbsent(move.nextKey, () => node(move.nextKey, levels.length))
            .incoming
            .add(GraphEdge(from, move));
      }
    }
    if (next.isEmpty) break;
    int weight(GraphNode n) =>
        n.incoming.fold(0, (sum, e) => sum + e.move.games.length);
    final level =
        (next.values.toList()..sort((a, b) => weight(b).compareTo(weight(a))))
            .take(maxPerLevel)
            .toList();
    // Ogni nodo vicino a quelli da cui arriva, per incrociare poche linee
    double center(GraphNode n) =>
        n.incoming.fold(0.0, (sum, e) => sum + e.from.row) / n.incoming.length;
    level.sort((a, b) {
      final order = center(a).compareTo(center(b));
      return order != 0 ? order : weight(b).compareTo(weight(a));
    });
    for (var i = 0; i < level.length; i++) {
      level[i].row = i - (level.length - 1) / 2;
      placed.add(level[i].key);
    }
    levels.add(level);
  }
  return levels;
}
