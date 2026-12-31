import 'dart:convert';
import 'dart:typed_data';

import 'package:chessboard_explorer/helper/chess_com_importer.dart';
import 'package:chessboard_explorer/helper/game_collection_storage.dart';
import 'package:chessboard_explorer/helper/saved_openings.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:chessboard_explorer/screens/game_collections_screen.dart';
import 'package:chessboard_explorer/widgets/mini_chessboard.dart';
import 'package:chessboard_explorer/widgets/variation_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> gameJson(int id, String pgn, String white, String black) {
  final userWon = (white == 'io') == pgn.endsWith('1-0');
  Map<String, dynamic> player(String name) => {
    'username': name,
    'rating': 1200,
    'result': (name == 'io') == userWon ? 'win' : 'resigned',
  };
  return {
    'url': 'https://www.chess.com/game/live/$id',
    'pgn': pgn,
    'eco':
        'https://www.chess.com/openings/${pgn.startsWith('1. e4') ? 'Kings-Pawn-Opening' : 'Queens-Pawn-Opening'}',
    'end_time': 1700000000 + id,
    'rules': 'chess',
    'white': player(white),
    'black': player(black),
  };
}

/// Le partite si leggono in un altro isolate: serve tempo reale.
Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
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
    await OpeningBook.load();
  });
  // Archivi in memoria: nei test dei widget non si può attendere il disco
  setUp(() async {
    for (final name in [
      gameCollectionsBox,
      savedOpeningsBox,
      'games.io',
      'games.io.rivale',
      'games.io.sconosciuto',
    ]) {
      await Hive.openBox<String>(name, bytes: Uint8List(0));
    }
  });
  tearDown(Hive.close);

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final importer = ChessComImporter(
      client: MockClient(
        (request) async => http.Response(
          jsonEncode(
            request.url.path.endsWith('archives')
                ? {
                    'archives': ['https://api.chess.com/x/games/2023/11'],
                  }
                : {
                    'games': [
                      gameJson(1, '1. e4 e5 2. Nf3 1-0', 'io', 'rivale'),
                      gameJson(2, '1. e4 c5 0-1', 'io', 'rivale'),
                      gameJson(3, '1. d4 d5 1-0', 'rivale', 'io'),
                    ],
                  },
          ),
          200,
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(home: GameCollectionsScreen(importer: importer)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> import(WidgetTester tester, String opponent) async {
    await tester.tap(find.text('Importa'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'io');
    await tester.enterText(find.byType(TextFormField).last, opponent);
    await tester.tap(find.widgetWithText(FilledButton, 'Importa'));
    await tester.pump();
  }

  testWidgets('importa, mostra le statistiche e apre una partita', (
    tester,
  ) async {
    await open(tester);
    await import(tester, 'rivale');
    await waitFor(tester, find.text('io contro rivale'));
    expect(find.text('Vinte 1, patte 0, perse 2'), findsOneWidget);
    expect((await loadGameCollections()).single.total, 3);

    await tester.tap(find.text('io contro rivale'));
    await tester.pump();
    await waitFor(tester, find.text('Le tue mosse'));
    expect(find.text('2 partite, punti 50%'), findsOneWidget);

    await tester.tap(find.text('e4'));
    await tester.pumpAndSettle();
    expect(find.text('Le mosse di rivale'), findsOneWidget);
    expect(find.text('1 partita, punti 100%'), findsOneWidget);

    await tester.tap(find.text('Io col Nero'));
    await tester.pumpAndSettle();
    expect(find.text('d4'), findsOneWidget);
    expect(find.text('e4'), findsNothing);

    await tester.tap(find.textContaining('Persa, '));
    await tester.pumpAndSettle();
    expect(find.text('rivale (1200) - io (1200)'), findsOneWidget);
    await tester.tap(find.byTooltip('Fine'));
    await tester.pumpAndSettle();
    expect(find.text('d5'), findsOneWidget);
  });

  testWidgets('di un solo giocatore: aperture, filoni e grafo', (tester) async {
    await open(tester);
    await tester.tap(find.text('Importa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tutte le partite di un giocatore'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'io');
    await tester.tap(find.text('Ultimi 12 mesi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tutte').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Importa'));
    await tester.pump();
    await waitFor(tester, find.text('Tutte le partite di io'));

    await tester.tap(find.text('Tutte le partite di io'));
    await tester.pump();
    await waitFor(tester, find.text('Le mosse di io'));

    await tester.tap(find.text('Aperture'));
    await tester.pumpAndSettle();
    // La famiglia viene dalle posizioni, non dal nome dato da Chess.com
    expect(find.text('Sicilian Defense'), findsOneWidget);
    await tester.tap(find.text("King's Knight Opening"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Studia l'apertura e le varianti"));
    await tester.pump(const Duration(seconds: 1));
    await waitFor(tester, find.byType(VariationCard));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('1. e4 e5 2. Nf3'));
    await tester.pumpAndSettle();
    expect(find.text('Le partite finiscono qui'), findsOneWidget);

    await tester.tap(find.byTooltip('Posizione iniziale'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grafo'));
    await tester.pumpAndSettle();
    expect(find.byType(MiniChessboard), findsNWidgets(2));
    await tester.tap(find.byType(MiniChessboard).last);
    await tester.pumpAndSettle();
    expect(find.text('1. e4'), findsOneWidget);
  });

  testWidgets('senza partite avvisa e non lascia una raccolta vuota', (
    tester,
  ) async {
    await open(tester);
    await import(tester, 'sconosciuto');
    await waitFor(tester, find.textContaining('Nessuna partita trovata'));
    expect(await loadGameCollections(), isEmpty);
  });
}
