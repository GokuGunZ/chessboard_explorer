import 'dart:typed_data';

import 'package:chessboard_explorer/helper/game_collection_storage.dart';
import 'package:chessboard_explorer/helper/noted_games.dart';
import 'package:chessboard_explorer/helper/opening_theory.dart';
import 'package:chessboard_explorer/helper/position_evaluator.dart';
import 'package:chessboard_explorer/helper/saved_openings.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:chessboard_explorer/screens/openings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

ImportedGame game(String url, String moves, {bool white = false}) =>
    ImportedGame(
      url: url,
      playedAt: DateTime.utc(2024, 1, 15),
      userIsWhite: white,
      result: GameResult.win,
      opening: 'Nome di Chess.com',
      moves: moves.split(' '),
    );

/// Le partite si leggono in un altro isolate: serve tempo reale.
Future<void> waitFor(WidgetTester tester, Finder finder) async {
  final loading = find.byType(CircularProgressIndicator);
  bool waiting() => finder.evaluate().isEmpty || loading.evaluate().isNotEmpty;
  for (var i = 0; i < 100 && waiting(); i++) {
    await tester.runAsync(() => Future.delayed(Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
  expect(finder, findsWidgets);
}

void main() {
  // L'elenco si legge in un altro isolate: va caricato fuori dal tempo finto
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await OpeningTheory.load(await OpeningBook.load());
  });
  setUp(() async {
    for (final name in [
      gameCollectionsBox,
      savedOpeningsBox,
      openingPreferencesBox,
      notedGamesBox,
      evaluationsBox,
      'games.io',
      'games.io.rivale',
    ]) {
      await Hive.openBox<String>(name, bytes: Uint8List(0));
    }
  });
  tearDown(Hive.close);

  Future<void> save(String opponent, List<ImportedGame> games) async {
    final collection = GameCollection(username: 'io', opponent: opponent);
    await saveMonth(
      collection.withMonth('2024/01', games, completed: true),
      '2024/01',
      games,
    );
  }

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: OpeningsScreen()));
    await waitFor(tester, find.byType(TabBarView));
  }

  testWidgets('dalle giocate alla scheda, alla variante e alla partita', (
    tester,
  ) async {
    final shared = game('1', 'e4 c6 d4 d5 e5 Bf5');
    await save('rivale', [shared]);
    // La stessa partita in due raccolte conta una volta
    await save('', [shared, game('2', 'd4 d5 c4 e6', white: true)]);
    await open(tester);

    await waitFor(tester, find.text("Queen's Gambit Declined"));
    await tester.tap(find.text('Col Nero'));
    await tester.pumpAndSettle();
    expect(find.text('1 partita, punti 100%'), findsOneWidget);
    await tester.tap(find.text('Caro-Kann Defense'));
    await tester.pumpAndSettle();
    expect(find.text('In breve'), findsOneWidget);

    await tester.tap(find.text('Varianti'));
    await waitFor(tester, find.text('Giocate (1)'));
    await tester.tap(find.text('Giocate (1)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('3. e5', findRichText: true), findsWidgets);
    await tester.tap(find.text('Advance Variation'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Giocate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giocate'));
    await tester.pumpAndSettle();
    expect(find.text('io col Nero: 1 partita, punti 100%'), findsOneWidget);
    await tester.tap(find.textContaining('Vinta, '));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Fine'), findsOneWidget);
  });

  testWidgets('salva, ritrova e toglie un\'apertura cercata', (tester) async {
    await open(tester);
    expect(find.textContaining('Importa le tue partite'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'caro kann');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Caro-Kann Defense'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Salva'));
    await tester.pumpAndSettle();
    expect(await loadSavedOpenings(), {'Caro-Kann Defense'});
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cancella la ricerca'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Caro-Kann Defense'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Togli dalle salvate'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('tocca il segnalibro'), findsOneWidget);
  });

  testWidgets('un errore tipico si rivede sulla scacchiera', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'karpov variation caro');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Caro-Kann Defense: Karpov Variation'));
    await tester.pumpAndSettle();
    final line = find.text('Matto in sei mosse');
    await tester.scrollUntilVisible(
      line,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(line);
    await tester.pumpAndSettle();
    await tester.tap(line);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('5. Qe2 Ngf6', findRichText: true),
      findsWidgets,
    );
    await tester.tap(find.byTooltip('Mossa successiva'));
    await tester.pumpAndSettle();
    // La scheda che si sta leggendo resta aperta
    expect(find.text('Stai guardando: Matto in sei mosse'), findsOneWidget);
    expect(find.text('Karpov Variation'), findsOneWidget);
    await tester.tap(find.text('Chiudi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Stai guardando'), findsNothing);
  });
}
