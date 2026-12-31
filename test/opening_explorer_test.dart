import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chessboard_explorer/helper/noted_games.dart';
import 'package:chessboard_explorer/helper/opening_explorer.dart';
import 'package:chessboard_explorer/helper/opening_theory.dart';
import 'package:chessboard_explorer/helper/saved_openings.dart';
import 'package:chessboard_explorer/models/noted_game.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:chessboard_explorer/screens/opening_detail_screen.dart';
import 'package:chessboard_explorer/screens/opening_graph_screen.dart';
import 'package:chessboard_explorer/widgets/noted_games_view.dart';
import 'package:chessboard_explorer/widgets/variation_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String asset(String name) => File('assets/openings/$name').readAsStringSync();

void main() {
  final book = OpeningBook.parse(asset('openings.tsv'), asset('sheets.json'));
  final theory = OpeningTheory.of(book.lines);
  final noted = parseNotedGames(asset('games.json'));

  OpeningExplorer explore(String name) =>
      OpeningExplorer(book, book.byName(name)!)..theory = theory;
  Variation pick(OpeningExplorer e, String shortName) => e
      .variationsAt(e.current)
      .firstWhere((v) => v.opening!.shortName == shortName);

  group('percorso', () {
    test('indietro cambia apertura e il ramo attivo resta in cima', () {
      final e = explore('Caro-Kann Defense');
      e.play(pick(e, 'Advance Variation').moves);
      expect(e.opening!.name, 'Caro-Kann Defense: Advance Variation');
      expect(e.moves.join(' '), 'e4 c6 d4 d5 e5');

      e.goTo(e.current - 1);
      expect(e.opening!.name, 'Caro-Kann Defense');
      expect(
        e.variationsAt(e.current).first.opening!.shortName,
        'Advance Variation',
      );
      expect(e.activeVariation!.shortName, 'Advance Variation');

      // Un'altra scelta sovrascrive la storia
      e.play(pick(e, 'Exchange Variation').moves);
      expect(e.moves.join(' '), startsWith('e4 c6 d4 d5 exd5'));
      expect(e.atEnd, isTrue);
    });

    test('tornare sul ramo attivo non cancella le mosse dopo', () {
      final e = explore('Caro-Kann Defense');
      e.play(['e5', 'Bf5']);
      e.goTo(2);
      e.play(['d4', 'd5', 'e5']);
      expect((e.current, e.moves.length), (5, 6));
      expect(e.atEnd, isFalse);
    });

    test('il tasto indietro torna dove è iniziata l\'apertura prima', () {
      final e = explore('Caro-Kann Defense');
      expect(e.canGoBack, isFalse);
      e.play(pick(e, 'Advance Variation').moves);
      e.goBack();
      expect((e.opening!.name, e.current), ('Caro-Kann Defense', 4));
      expect(e.canGoBack, isFalse);
    });

    test('una linea della scheda non cambia apertura', () {
      final e = explore('Ruy Lopez');
      e.study('prova', 'e4 e5 Nf3 Nc6 Bb5 a6 Ba4 d6'.split(' '), 8);
      expect(e.opening!.name, 'Ruy Lopez');
      e.goTo(7);
      expect(e.opening!.name, 'Ruy Lopez');
      e.goBack();
      expect((e.lesson, e.current), (null, 5));
      // Uscire dalla linea con un'altra mossa torna all'esplorazione
      e.study('prova', 'e4 e5 Nf3 Nc6 Bb5 a6 Ba4 d6'.split(' '), 5);
      e.play(['Nf6']);
      expect(e.lesson, isNull);
      expect(e.opening!.name, 'Ruy Lopez: Berlin Defense');
    });

    test('dalla posizione iniziale si vedono le prime mosse', () {
      final e = explore('Caro-Kann Defense')..goTo(0);
      expect(e.opening, isNull);
      final first = e.variationsAt(0);
      expect(first.first.opening!.name, "King's Pawn Game");
      expect(
        first.map((v) => v.opening!.name),
        containsAll(["King's Pawn Game", "Queen's Pawn Game"]),
      );
    });

    test('le varianti decise prima partono dal punto giusto', () {
      final e = explore('Caro-Kann Defense');
      final earlier = e.earlierVariations;
      final knights = earlier.firstWhere(
        (v) => v.opening!.shortName == 'Two Knights Attack',
      );
      expect(knights.labels.first, '2. Nc3');
      e.follow(knights);
      expect(e.opening, knights.opening);
      expect(e.moves, knights.opening!.moves);
    });

    test('le varianti arrivano davvero alla loro posizione', () {
      for (final name in [
        'Caro-Kann Defense',
        'Sicilian Defense',
        'Ruy Lopez',
        "Queen's Gambit",
      ]) {
        final e = explore(name);
        final all = e.variationsAt(e.current);
        expect(all.map((v) => v.opening).toSet(), hasLength(all.length));
        for (final v in all) {
          expect(book.byPosition[v.key], v.opening, reason: name);
          expect(v.squares.length, inInclusiveRange(2, 4));
        }
      }
    });

    test('nel grafo le strade non prese si vedono senza seguito', () {
      final e = explore('Caro-Kann Defense');
      e.play(pick(e, 'Advance Variation').moves);
      final layers = e.layers;
      expect(layers.last.chosen, isNull);
      expect(layers.last.from, 5);
      for (final (i, layer) in layers.indexed.take(layers.length - 1)) {
        expect(layer.variations.first, layer.chosen);
        expect(layer.chosen!.key, e.keyAt(layer.chosenPly!));
        expect(layer.chosenPly, layers[i + 1].from);
      }
      expect(layers.length, greaterThan(3));
    });
  });

  group('partite note', () {
    test('sono tutte legali e collegate a un\'apertura', () {
      expect(noted, hasLength(50));
      for (final game in noted) {
        expect(game.positions, hasLength(game.moves.length + 1));
        expect(game.openingIn(book), isNotNull, reason: game.players);
        if (game.opening.isNotEmpty) {
          expect(book.byName(game.opening), isNotNull);
        }
      }
      List<String> of(String name) => [
        for (final g in noted)
          if (g.belongsTo(book.byName(name)!, book)) g.players,
      ];
      expect(of('Caro-Kann Defense'), contains('Jacques Mieses - Marcus Kann'));
      expect(of('Ruy Lopez'), isNot(contains('Jacques Mieses - Marcus Kann')));
      expect(of('Nimzowitsch Defense'), hasLength(1));
      expect(of('Grünfeld Defense'), contains('Donald Byrne - Bobby Fischer'));
    });

    test('un PGN con commenti e varianti si legge', () {
      final game = NotedGame.fromPgn('''
[White "Rossi"]
[Black "?"]
[Date "2020.05.01"]

1. e4 {bene :)} c6 (1... e5 2. Nf3 (2. f4)) 2. d4 d5 1-0''');
      expect(game.players, 'Rossi - Nero');
      expect((game.year, game.result), (2020, '1-0'));
      expect(game.moves, ['e4', 'c6', 'd4', 'd5']);
      expect(() => NotedGame.fromPgn('ciao'), throwsFormatException);
      expect(() => NotedGame.fromPgn('1. e4 e4'), throwsFormatException);
      expect(() => NotedGame.fromPgn(''), throwsFormatException);
    });
  });

  group('schermate', () {
    setUpAll(() => OpeningTheory.load(book));
    setUp(() async {
      for (final name in [savedOpeningsBox, notedGamesBox]) {
        await Hive.openBox<String>(name, bytes: Uint8List(0));
      }
    });
    tearDown(Hive.close);

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: home));
      await settle(tester);
    }

    Finder title(String text) =>
        find.descendant(of: find.byType(AppBar), matching: find.text(text));

    testWidgets('card, titolo, scacchiera e indietro vanno insieme', (
      tester,
    ) async {
      await open(
        tester,
        OpeningDetailScreen(
          book: book,
          opening: book.byName('Caro-Kann Defense')!,
        ),
      );
      await tester.tap(find.text('Varianti'));
      await tester.pumpAndSettle();
      final advance = find.widgetWithText(VariationCard, 'Advance Variation');
      await tester.scrollUntilVisible(
        advance,
        200,
        scrollable: find
            .descendant(
              of: find.byType(TabBarView),
              matching: find.byType(Scrollable),
            )
            .last,
      );
      await tester.pumpAndSettle();
      await tester.tap(advance);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(title('Advance Variation'), findsOneWidget);
      expect(title('Difesa Caro-Kann'), findsNothing);

      await tester.tap(find.byTooltip('Mossa precedente'));
      await tester.pumpAndSettle();
      expect(title('Difesa Caro-Kann'), findsOneWidget);
      final first = tester.widget<VariationCard>(
        find.byType(VariationCard).first,
      );
      expect(first.variation.opening!.shortName, 'Advance Variation');
      expect(first.highlighted, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('scegliendo nel grafo cambia anche la pagina sotto', (
      tester,
    ) async {
      await open(
        tester,
        OpeningDetailScreen(
          book: book,
          opening: book.byName('Caro-Kann Defense')!,
        ),
      );
      await tester.tap(find.byTooltip('Grafo'));
      await tester.pumpAndSettle();
      final advance = find.widgetWithText(VariationCard, 'Advance Variation');
      expect(advance, findsOneWidget);
      tester.widget<VariationCard>(advance).onTap!();
      await tester.pumpAndSettle();
      expect(title('Advance Variation'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Grafo'), findsOneWidget);
      expect(title('Advance Variation'), findsOneWidget);
    });

    testWidgets('nel grafo si tocca anche una strada non presa', (
      tester,
    ) async {
      final e = explore('Sicilian Defense: Najdorf Variation')..goTo(9);
      await open(tester, OpeningGraphScreen(explorer: e, flipped: true));
      // Nel livello della posizione corrente, sopra le varianti successive
      await tester.tap(find.widgetWithText(VariationCard, 'Prins Variation'));
      await tester.pumpAndSettle();
      expect(e.opening!.shortName, 'Prins Variation');
      expect(e.atEnd, isTrue);
      expect(title('Prins Variation'), findsOneWidget);
    });

    testWidgets('cerca fra i maestri, aggiunge e toglie una partita', (
      tester,
    ) async {
      final caro = book.byName('Caro-Kann Defense')!;
      final masters = MasterGames(
        client: MockClient((request) async {
          if (request.url.path == '/masters') {
            return http.Response(
              jsonEncode({
                'topGames': [
                  {
                    'id': 'abc',
                    'winner': 'black',
                    'white': {'name': 'Bianchi'},
                    'black': {'name': 'Neri'},
                    'year': 2001,
                  },
                ],
              }),
              200,
            );
          }
          expect(request.url.path, '/masters/pgn/abc');
          return http.Response(
            '[White "Bianchi"]\n[Black "Neri"]\n\n1. e4 c6 2. d4 d5 0-1',
            200,
          );
        }),
      );
      await open(
        tester,
        Scaffold(
          body: NotedGamesView(
            book: book,
            opening: caro,
            position: caro.main.key,
            masters: masters,
          ),
        ),
      );
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Cerca fra i maestri'),
        200,
        scrollable: list,
      );
      await tester.tap(find.text('Cerca fra i maestri'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Bianchi - Neri'),
        200,
        scrollable: list,
      );
      await tester.tap(find.text('Bianchi - Neri'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Aggiungi alle partite note'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect((await loadAddedGames()).values.single.source, endsWith('abc'));

      await tester.scrollUntilVisible(
        find.text('Aggiunte da te'),
        -300,
        scrollable: list,
      );
      await tester.tap(find.byTooltip('Togli'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Togli'));
      await tester.pumpAndSettle();
      expect(await loadAddedGames(), isEmpty);
    });
  });
}
