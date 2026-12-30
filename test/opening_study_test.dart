import 'dart:convert';
import 'dart:typed_data';

import 'package:chessboard_explorer/helper/game_collection_storage.dart';
import 'package:chessboard_explorer/helper/opening_study.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

var _id = 0;
ImportedGame game(
  String moves, [
  GameResult result = GameResult.win,
  String opening = 'Queens Gambit Declined',
]) => ImportedGame(
  url: '${_id++}',
  playedAt: DateTime.utc(2024, 1, 15),
  userIsWhite: true,
  result: result,
  opening: opening,
  moves: moves.split(' '),
);

void main() {
  test('le famiglie raccolgono le varianti della stessa apertura', () {
    expect(
      openingFamily('Sicilian Defense Alapin Variation'),
      'Sicilian Defense',
    );
    expect(openingFamily('Closed Sicilian Defense'), 'Sicilian Defense');
    expect(openingFamily('Queens Gambit Declined'), 'Queens Gambit');
    expect(openingFamily('London System'), 'London System');
    expect(openingFamily('Undefined'), 'Undefined');
    expect(openingFamily(''), 'Senza nome');
  });

  test('una configurazione raccoglie gli ordini di mosse diversi', () {
    final index = PositionIndex([
      game('d4 d5 c4 e6 Nc3'),
      game('d4 d5 c4 e6 Nf3', GameResult.loss),
      game('c4 e6 d4 d5 Nc3', GameResult.loss),
      game('e4 e5', GameResult.win, 'Kings Pawn Opening'),
    ]);
    final key = positionsOf(['d4', 'd5', 'c4', 'e6']).last;

    expect(index.gamesAt(key), hasLength(3));
    final orders = index.ordersTo(key);
    expect(orders.map((o) => o.moves.join(' ')), [
      'd4 d5 c4 e6',
      'c4 e6 d4 d5',
    ]);
    expect(orders.map((o) => o.results.score), [0.5, 0]);
  });

  test('un filone arriva fin dove le partite restano insieme', () {
    final index = PositionIndex([
      game('d4 d5 c4 e6 Nc3 Nf6 Bg5'),
      game('d4 d5 c4 e6 Nc3 Nf6 Nf3', GameResult.loss),
      game('c4 e6 d4 d5 Nc3 c5'),
      game('c4 e6 d4 d5 Nc3 c5', GameResult.draw),
      game('e4 e5', GameResult.win, 'Kings Pawn Opening'),
    ]);
    final families = openingFamilies(index);
    expect(families.map((f) => f.name), [
      'Queens Gambit',
      'Kings Pawn Opening',
    ]);

    final lines = families.first.lines;
    expect(lines.map((l) => l.path.last.san), unorderedEquals(['Nf6', 'c5']));
    expect(lines.every((l) => l.games.length == 2), isTrue);
    expect(families.last.lines.single.path.map((s) => s.san), ['e4', 'e5']);
  });

  test('nel grafo le strade diverse si ricongiungono', () {
    final index = PositionIndex([
      game('d4 d5 c4 e6 Nc3'),
      game('d4 d5 c4 e6 Nc3'),
      game('c4 e6 d4 d5 Nc3'),
      game('c4 e6 d4 d5 Nc3'),
      game('e4 e5'),
    ]);
    final levels = buildLineGraph(index, initialPositionKey);
    expect(levels.map((l) => l.length), [1, 2, 2, 2, 1, 1]);
    final joined = levels[4].single;
    expect(joined.incoming, hasLength(2));
    expect(joined.results.total, 4);
    // Il percorso porta davvero a quella posizione
    final path = joined.path;
    expect(positionsOf([for (final s in path) s.san]).last, joined.key);
  });

  test("ripetere la posizione non manda in ciclo grafo e filoni", () {
    final index = PositionIndex([
      game('Nf3 Nf6 Ng1 Ng8 Nf3 Nf6 Ng1 Ng8'),
      game('Nf3 Nf6 Ng1 Ng8 Nf3 Nf6 Ng1 Ng8'),
    ]);
    expect(buildLineGraph(index, initialPositionKey), hasLength(4));
    expect(openingFamilies(index).single.lines, isEmpty);
  });

  test('con poche partite il risultato pesa meno', () {
    final sorted = sortOpenings(
      const [ResultCount(1, 0, 0), ResultCount(15, 0, 5), ResultCount(0, 0, 9)],
      (r) => r,
      OpeningSort.best,
      0.5,
    );
    expect(sorted.map((r) => r.total), [20, 1, 9]);
  });

  test('le raccolte della prima versione si leggono ancora', () async {
    await Hive.openBox<String>(gameCollectionsBox, bytes: Uint8List(0));
    await Hive.openBox<String>('games.io.rivale', bytes: Uint8List(0));
    addTearDown(Hive.close);
    final old = GameCollection(username: 'Io', opponent: 'Rivale');
    await Hive.box<String>(gameCollectionsBox).put(
      old.id,
      jsonEncode({
        'username': 'Io',
        'opponent': 'Rivale',
        'completedMonths': ['2024/01'],
        'games': [game('e4 e5').toJson(), game('d4', GameResult.loss).toJson()],
      }),
    );

    final read = (await loadGameCollections()).single;
    expect((read.wins, read.losses), (1, 1));
    expect(read.completedMonths, {'2024/01'});
    expect(decodeGames(await loadRawGames(read)), hasLength(2));
    // La seconda lettura usa già il nuovo formato
    expect((await loadGameCollections()).single.total, 2);
    expect(decodeGames(await loadRawGames(read)), hasLength(2));
  });
}
