import 'dart:convert';

import 'package:chess/chess.dart' as ch;
import 'package:chessboard_explorer/helper/chess_com_importer.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> gameJson(
  String id, {
  String white = 'Io',
  String black = 'Rivale',
  String whiteResult = 'win',
  String blackResult = 'resigned',
  String rules = 'chess',
  String pgn = '1. e4 {[%clk 0:03:00]} 1... e5 {[%clk 0:02:59.1]} 1-0',
  String? setup,
}) => {
  'url': 'https://www.chess.com/game/live/$id',
  'pgn': '[Event "Live Chess"]\n[Result "1-0"]\n\n$pgn\n',
  'end_time': 1700000000 + int.parse(id),
  'time_class': 'blitz',
  'rules': rules,
  'initial_setup': ?setup,
  'white': {'username': white, 'rating': 1200, 'result': whiteResult},
  'black': {'username': black, 'rating': 1300, 'result': blackResult},
  'eco': 'https://www.chess.com/openings/Vienna-Game-3...g6-4.Bg2',
};

List<ImportedGame> parse(
  List<Map<String, dynamic>> games, {
  String opponent = 'RIVALE',
}) => parseMonth((
  body: jsonEncode({'games': games}),
  username: 'io',
  opponent: opponent,
));

ImportedGame game(String moves, GameResult result) => ImportedGame(
  url: moves,
  playedAt: DateTime(2024),
  userIsWhite: true,
  result: result,
  moves: moves.split(' '),
);

void main() {
  group('lettura delle partite', () {
    test('tiene solo quelle contro la persona cercata', () {
      final games = parse([
        gameJson('1'),
        gameJson('2', white: 'Rivale', black: 'IO'),
        gameJson('3', black: 'Altro'),
      ]);
      expect(games.map((g) => g.userIsWhite), [true, false]);
      expect(games.map((g) => g.result), [GameResult.win, GameResult.loss]);
      expect(games.first.moves, ['e4', 'e5']);
      expect(games.first.userRating, 1200);
      expect(games.last.userRating, 1300);
      expect(games.first.opening, 'Vienna Game');
    });

    test("dal nome dell'apertura toglie le mosse", () {
      expect(
        openingName('https://x/Sicilian-Defense-Alapin-Variation...4.h3-Nc6'),
        'Sicilian Defense Alapin Variation',
      );
      expect(openingName(''), '');
    });

    test('senza avversario tiene tutte le partite del giocatore', () {
      final games = parse([
        gameJson('1'),
        gameJson('2', white: 'Altro', black: 'IO'),
        gameJson('3', white: 'Altro', black: 'Terzo'),
      ], opponent: '');
      expect(games.map((g) => g.opponent), ['Rivale', 'Altro']);
    });

    test('le patte valgono per entrambi', () {
      final games = parse([
        gameJson('1', whiteResult: 'agreed', blackResult: 'agreed'),
      ]);
      expect(games.single.result, GameResult.draw);
    });

    test('scarta varianti, altre partenze e partite illeggibili', () {
      final games = parse([
        gameJson('1', rules: 'chess960'),
        gameJson('2', setup: '8/8/8/4k3/8/4K3/4P3/8 w - - 0 1'),
        gameJson('3', pgn: '1. e4 Ke4 1-0'),
        gameJson('4'),
      ]);
      expect(games.single.url, endsWith('/4'));
    });

    test('una raccolta salvata si rilegge uguale', () {
      final saved = GameCollection(
        username: 'io',
        opponent: 'rivale',
        completedMonths: {'2023/10'},
        syncedAt: DateTime(2024),
      ).withMonth('2023/11', parse([gameJson('1')]), completed: true).toJson();
      final read = GameCollection.fromJson(jsonDecode(jsonEncode(saved)));
      expect(read.toJson(), saved);
    });
  });

  group('posizioni', () {
    test('la stessa posizione con un altro ordine di mosse coincide', () {
      expect(
        positionsOf(['e4', 'e5', 'Nf3']).last,
        positionsOf(['Nf3', 'e5', 'e4']).last,
      );
    });

    test("l'en passant distingue la posizione solo se è possibile", () {
      expect(positionsOf(['e4']).last, endsWith(' -'));
      expect(positionsOf(['e4', 'a6', 'e5', 'd5']).last, endsWith(' d6'));
    });

    test('arrocco, promozione, scacco e ambiguità come nella libreria', () {
      const moves =
          'e4 e5 Nf3 Nc6 Bc4 Bc5 O-O Nf6 d3 d6 Nbd2 Bg4 c3 Qd7 b4 Bb6 a4 a6 '
          'a5 Ba7 b5 axb5 Bxb5 O-O-O a6 Bxf2+ Rxf2 Bxf3 axb7+ Kb8 Ra8+ Nxa8 '
          'bxa8=Q+ Kxa8 Nxf3';
      final reference = ch.Chess();
      final fast = ch.Chess();
      for (final san in moves.split(' ')) {
        final expected = reference.move(san);
        expect(playSan(fast, san), expected, reason: san);
        expect(fast.fen, reference.fen, reason: san);
      }
    });

    test('ritrova la notazione di una mossa', () {
      final keys = positionsOf(['e4', 'e5', 'Nf3', 'Nc6', 'Bb5', 'a6', 'O-O']);
      expect(sanBetween(keys[6], keys[7]), 'O-O');
      expect(sanBetween(keys[0], keys[7]), isNull);
    });
  });

  test('le statistiche contano mosse e risultati per posizione', () {
    final index = PositionIndex([
      game('e4 e5 Nf3', GameResult.win),
      game('Nf3 e5 e4', GameResult.draw),
      game('e4 c5', GameResult.loss),
      // Torna due volte alla posizione iniziale: conta una volta sola
      game('Nf3 Nf6 Ng1 Ng8 Nf3 Nf6', GameResult.loss),
    ]);

    expect(index.gamesAt(initialPositionKey), hasLength(4));
    final moves = {
      for (final m in index.movesAt(initialPositionKey)) m.san: m.results,
    };
    expect(moves.keys, unorderedEquals(['e4', 'Nf3']));
    expect(moves['e4']!.score, 0.5);
    expect(moves['Nf3']!.total, 2);
    expect(moves['Nf3']!.score, 0.25);
    expect(index.gamesAt(positionsOf(['e4', 'e5', 'Nf3']).last), hasLength(2));
  });

  group('scarico', () {
    final requests = <String>[];
    late Map<String, http.Response Function()> pages;
    http.Response month(List<Map<String, dynamic>> games) =>
        http.Response(jsonEncode({'games': games}), 200);
    final importer = ChessComImporter(
      client: MockClient((request) async {
        requests.add(request.url.pathSegments.skip(4).join('/'));
        return pages[requests.last]?.call() ?? http.Response('{}', 404);
      }),
      retryDelay: Duration.zero,
      now: () => DateTime.utc(2024, 3, 15),
    );
    final empty = GameCollection(username: 'Io', opponent: 'Rivale');
    final saved = <String, List<ImportedGame>>{};
    Future<bool> keepGoing(
      GameCollection c,
      String month,
      List<ImportedGame> games,
      int done,
      int total,
    ) async {
      saved[month] = games;
      return true;
    }

    setUp(() {
      requests.clear();
      saved.clear();
      pages = {
        'archives': () => http.Response(
          jsonEncode({
            'archives': [
              for (final m in ['2024/01', '2024/02', '2024/03'])
                'https://api.chess.com/pub/player/io/games/$m',
            ],
          }),
          200,
        ),
        '2024/01': () => month([gameJson('1')]),
        '2024/02': () => month([gameJson('2')]),
        '2024/03': () => month([gameJson('3')]),
      };
    });

    test('un aggiornamento rilegge solo il mese in corso', () async {
      final first = await importer.sync(empty, onMonth: keepGoing);
      expect(first.total, 3);
      expect(saved.keys, ['2024/03', '2024/02', '2024/01']);
      expect(first.syncedAt, isNotNull);

      requests.clear();
      final second = await importer.sync(first, onMonth: keepGoing);
      expect(requests, ['archives', '2024/03']);
      expect(second.total, 3);
    });

    test('il periodo scelto limita i mesi, e si può allargare', () async {
      final recent = GameCollection(
        username: 'Io',
        fromMonth: importer.monthsAgo(2),
      );
      final first = await importer.sync(recent, onMonth: keepGoing);
      expect(requests, ['archives', '2024/03', '2024/02']);

      requests.clear();
      final all = await importer.sync(
        first.extendedTo(null),
        onMonth: keepGoing,
      );
      expect(requests, ['archives', '2024/03', '2024/01']);
      expect(all.total, 3);
    });

    test("un'importazione interrotta riprende da dov'era", () async {
      late GameCollection partial;
      await importer.sync(
        empty,
        onMonth: (c, month, games, done, total) async {
          partial = c;
          return done < 2;
        },
      );
      expect(partial.syncedAt, isNull);
      expect(partial.total, 2);

      requests.clear();
      final all = await importer.sync(partial, onMonth: keepGoing);
      expect(requests, ['archives', '2024/03', '2024/01']);
      expect(all.total, 3);
    });

    test('se Chess.com chiede di rallentare riprova', () async {
      var calls = 0;
      pages['2024/02'] = () =>
          ++calls < 3 ? http.Response('', 429) : month([gameJson('2')]);
      final all = await importer.sync(empty, onMonth: keepGoing);
      expect(calls, 3);
      expect(all.total, 3);
    });

    test('utente inesistente ed errori hanno un messaggio chiaro', () async {
      pages['2024/02'] = () => http.Response('', 403);
      await expectLater(
        importer.sync(empty, onMonth: keepGoing),
        throwsA(isA<ImportException>()),
      );
      pages.clear();
      await expectLater(
        importer.sync(empty, onMonth: keepGoing),
        throwsA(
          isA<ImportException>().having(
            (e) => e.message,
            'messaggio',
            contains('non trovato'),
          ),
        ),
      );
    });
  });
}
