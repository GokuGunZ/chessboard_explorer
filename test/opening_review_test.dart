import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chessboard_explorer/helper/opening_review.dart';
import 'package:chessboard_explorer/helper/opening_theory.dart';
import 'package:chessboard_explorer/helper/position_evaluator.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/helper/studied_games.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:chessboard_explorer/widgets/review_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String asset(String name) => File('assets/openings/$name').readAsStringSync();

var _id = 0;
ImportedGame game(
  String moves, {
  bool white = true,
  GameResult result = GameResult.win,
}) => ImportedGame(
  url: '${_id++}',
  playedAt: DateTime.utc(2024),
  userIsWhite: white,
  result: result,
  opening: '',
  moves: moves.split(' '),
);

String keyOf(String moves) => positionsOf(moves.split(' ')).last;

/// Risposta di Lichess: mosse UCI con il punteggio dal lato del Bianco.
http.Response reply(Map<String, int> scores, {int depth = 40}) => http.Response(
  jsonEncode({
    'depth': depth,
    'pvs': [
      for (final MapEntry(:key, :value) in scores.entries)
        {'moves': '$key a7a6', 'cp': value},
    ],
  }),
  200,
);

void main() {
  final book = OpeningBook.parse(asset('openings.tsv'), asset('sheets.json'));
  final theory = OpeningTheory.of(book.lines);

  StudiedGames studied(List<ImportedGame> games) => StudiedGames(
    username: 'io',
    white: PositionIndex(games.where((g) => g.userIsWhite)),
    black: PositionIndex(games.where((g) => !g.userIsWhite)),
    book: book,
  );

  setUp(() => Hive.openBox<String>(evaluationsBox, bytes: Uint8List(0)));
  tearDown(Hive.close);

  test('le linee note comprendono ogni posizione con un nome', () {
    expect(theory.positions.toSet(), containsAll(book.byPosition.keys));
    expect(theory.movesAt(initialPositionKey).take(2), {'e4', 'd4'});
    expect(theory.movesAt(keyOf('e4 c6 d4')).first, 'd5');
    expect(theory.movesAt(keyOf('a3 a6 a4')), isEmpty);
  });

  test('chi rientra con un altro ordine di mosse non è uscito', () {
    final exits = findTheoryExits(
      studied([
        game('d4 c6 e4 d5 e5 h5 a3'), // Caro-Kann per trasposizione
        game('e4 e5 Nf3 Nc6 Bb5 a6 Ba4 h5'), // esce l'avversario
        game('e4 e5 Nf3 Nc6 Bb5 a6 h4'), // esce il giocatore
        game('e4 e5 Nf3 Nc6 Bb5 a6 h4'),
        game('e4 c6'), // finisce dentro le linee note
      ]),
      theory,
      colors: [true],
    );
    expect(exits.byPlayer + exits.byOpponent + exits.followed, 5);
    expect(exits.followed, 1);
    expect(exits.moves.first.label, '4. h4');
    expect(exits.moves.first.games, hasLength(2));
    expect(exits.moves.any((m) => m.san == 'd4'), isFalse);
  });

  test('le mosse da controllare sono solo quelle del giocatore', () {
    final games = studied([
      game('e4 c6 d4'),
      game('e4 e5'),
      game('d4 d5', white: false),
    ]);
    final all = movesToReview(games, colors: [true, false]);
    expect(all.first.single.san, 'e4');
    expect(all.expand((m) => m).map((m) => m.san), ['e4', 'd4', 'd5']);
    final caro = movesToReview(
      games,
      opening: book.byName('Caro-Kann Defense'),
      colors: [true],
    );
    expect(caro.expand((m) => m).map((m) => m.games.length), [1, 1]);
  });

  test('l\'arrocco si traduce come lo scrive Lichess', () {
    const line = 'e4 e5 Nf3 Nc6 Bc4 Bc5';
    final before = keyOf(line);
    expect(uciBetween(before, keyOf('$line O-O')), 'e1h1');
    expect(sanOfUci(before, 'e1h1'), 'O-O');
    expect(sanOfUci(before, 'c2c3'), 'c3');
    expect(sanOfUci(before, 'e2e4'), isNull);
  });

  test('il giudizio vale per entrambi i colori', () async {
    PlayerMove move(String line, String san) {
      final moves = line.split(' ');
      return PlayerMove(
        key: keyOf(line),
        nextKey: keyOf('$line $san'),
        san: san,
        line: moves,
      )..games.add(game('$line $san'));
    }

    final black = move('e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5', 'h6');
    final scores = {
      black.key: const Evaluation([(uci: 'd7d5', score: 19)]),
      black.nextKey!: const Evaluation([(uci: 'g5f7', score: 530)]),
    };
    final result = await judgeMoves([black], (key) async => scores[key]);
    expect(result.judged.single.loss, 511);
    expect(result.judged.single.severity, 'Errore grave');

    final white = move('e4 c6', 'd4');
    final good = await judgeMoves(
      [white],
      (_) async => const Evaluation([
        (uci: 'g1f3', score: 40),
        (uci: 'd2d4', score: 31),
      ]),
    );
    expect(good.judged.single.loss, 9);
    expect(good.judged.single.isMistake, isFalse);

    final later = await judgeMoves([white], (_) async => null);
    expect((later.waiting, later.unknown), (1, 0));
    final missing = await judgeMoves([
      white,
    ], (_) async => const Evaluation([]));
    expect((missing.waiting, missing.unknown), (0, 1));
  });

  test('le valutazioni si conservano, quelle mancanti per 30 giorni', () async {
    var requests = 0;
    var now = DateTime.utc(2027);
    final evaluator = PositionEvaluator(
      pause: Duration.zero,
      now: () => now,
      client: MockClient((request) async {
        requests++;
        expect(request.url.queryParameters.keys, {'fen', 'multiPv'});
        return request.url.queryParameters['fen']!.startsWith('rnbqkbnr/pp')
            ? http.Response(
                '{"depth":40,"pvs":[{"moves":"d2d4","mate":-3}]}',
                200,
              )
            : http.Response('{"error":"Not found"}', 404);
      }),
    );
    final box = await evaluator.open();
    final found = keyOf('e4');
    final missing = keyOf('e4 a5');
    expect(evaluator.cached(box, found), isNull);
    expect((await evaluator.fetch(box, found)).score, -1000);
    expect((await evaluator.fetch(box, missing)).score, isNull);
    expect(evaluator.cached(box, found)!.score, -1000);
    expect(evaluator.cached(box, missing)!.lines, isEmpty);
    now = now.add(const Duration(days: 31));
    expect(evaluator.cached(box, missing), isNull);
    expect(evaluator.cached(box, found), isNotNull);
    expect(requests, 2);
  });

  test('una valutazione poco profonda non conta', () async {
    final evaluator = PositionEvaluator(
      pause: Duration.zero,
      client: MockClient((_) async => reply({'e2e4': 30}, depth: 12)),
    );
    final box = await evaluator.open();
    expect((await evaluator.fetch(box, initialPositionKey)).lines, isEmpty);
  });

  group('scheda Da rivedere', () {
    // Le linee note si calcolano in un altro isolate, fuori dal tempo finto
    setUpAll(() => OpeningTheory.load(book));

    Future<List<List<String>>> open(
      WidgetTester tester,
      MockClientHandler handler,
    ) async {
      tester.view.physicalSize = const Size(1080, 4800);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      final opened = <List<String>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReviewView(
              studied: studied([
                game('e4 c6 d4 d5 h4'),
                game('e4 c6 d4 d5 h4'),
              ]),
              colors: const [true],
              onOpen: opened.add,
              evaluator: PositionEvaluator(
                pause: Duration.zero,
                client: MockClient(handler),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      return opened;
    }

    testWidgets('chiede a Lichess solo quando serve e apre la mossa', (
      tester,
    ) async {
      var requests = 0;
      final opened = await open(tester, (request) async {
        requests++;
        final fen = request.url.queryParameters['fen']!;
        return switch (fen) {
          _ when fen.startsWith('rnbqkbnr/pppppppp/8/8/8/8') => reply({
            'e2e4': 30,
          }),
          _ when fen.startsWith('rnbqkbnr/pp1ppppp') => reply({'d2d4': 31}),
          _ when fen.contains(' b ') => reply({'d5e4': -95}),
          _ => reply({'b1c3': 24}),
        };
      });
      expect(requests, 0);
      expect(find.textContaining('Esce per primo io in 2'), findsOneWidget);

      await tester.tap(find.text('Controlla le mosse'));
      await tester.pumpAndSettle();
      expect(find.text('3. h4  Errore (-1,2)'), findsOneWidget);
      expect(find.text('Meglio 3. Nc3'), findsOneWidget);
      expect(find.text('Controlla altre'), findsNothing);
      expect(requests, 4);
      await tester.tap(find.text('3. h4  Errore (-1,2)'));
      expect(opened.single.join(' '), 'e4 c6 d4 d5 h4');
    });

    testWidgets('se Lichess rallenta avvisa e si può riprendere', (
      tester,
    ) async {
      await open(tester, (_) async => http.Response('', 429));
      await tester.tap(find.text('Controlla le mosse'));
      await tester.pumpAndSettle();
      expect(find.textContaining('chiede di rallentare'), findsOneWidget);
      expect(find.text('Controlla le mosse'), findsOneWidget);
    });
  });
}
