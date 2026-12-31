import 'dart:convert';
import 'dart:io';

import 'package:chess/chess.dart' as ch;
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/helper/studied_games.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:flutter_test/flutter_test.dart';

String asset(String name) => File('assets/openings/$name').readAsStringSync();

ImportedGame game(String moves, GameResult result) => ImportedGame(
  url: moves,
  playedAt: DateTime.utc(2024),
  userIsWhite: true,
  result: result,
  opening: '',
  moves: moves.split(' '),
);

void main() {
  final book = OpeningBook.parse(asset('openings.tsv'), asset('sheets.json'));
  Opening named(String name) => book.byName(name)!;

  test("le posizioni dell'elenco sono quelle che l'app calcola", () {
    final lines = const LineSplitter().convert(asset('openings.tsv'));
    expect(lines.length, greaterThan(3800));
    for (final line in lines) {
      final [_, name, moves, key] = line.split('\t');
      expect(positionsOf(moves.split(' ')).last, key, reason: name);
    }
  });

  test('famose e nomi italiani esistono nell\'elenco', () {
    for (final name in [
      for (final group in famousOpenings) ...group.names,
      ...italianNames.keys,
    ]) {
      expect(book.byName(name), isNotNull, reason: name);
    }
  });

  test('le schede hanno mosse legali e rimandi giusti', () {
    expect(book.sheets, hasLength(46));
    for (final sheet in book.sheets) {
      expect(
        book.recognize(positionsOf(sheet.moves))?.name,
        sheet.opening,
        reason: 'le mosse portano a un\'altra apertura',
      );
      for (final branch in sheet.branches) {
        expect(book.byName(branch.opening), isNotNull, reason: branch.opening);
      }
      for (final line in [...sheet.mistakes, ...sheet.games]) {
        expect(positionsOf(line.moves), hasLength(line.moves.length + 1));
        expect(line.ply, lessThanOrEqualTo(line.moves.length));
      }
    }
  });

  test('il matto descritto nella variante Karpov è davvero matto', () {
    final line = book
        .sheetOf(named('Caro-Kann Defense: Karpov Variation'))!
        .mistakes
        .single;
    final board = ch.Chess();
    for (final san in line.moves) {
      playSan(board, san);
    }
    expect(board.in_checkmate, isTrue);
  });

  test('la gerarchia segue famiglia, variante e sottovariante', () {
    final sub = named('Sicilian Defense: Najdorf Variation, English Attack');
    expect(sub.shortName, 'English Attack');
    expect(sub.parent!.name, 'Sicilian Defense: Najdorf Variation');
    expect(sub.family.name, 'Sicilian Defense');
    // L'elenco abbrevia "Advance Variation" nelle sue sottovarianti
    final advance = named('Caro-Kann Defense: Advance, Short Variation');
    expect(advance.shortName, 'Short Variation');
    expect(advance.parent!.name, 'Caro-Kann Defense: Advance Variation');
    expect(book.byName('Caro-Kann Defense: Advance'), isNull);
    // Una famiglia senza riga propria usa la linea di una sua variante
    expect(named('Torre Attack').moves, isNotEmpty);
  });

  test('da 1. e4 si raggiungono solo le famiglie vicine', () {
    final names = book
        .familiesFrom(named("King's Pawn Game"))
        .map((o) => o.name);
    expect(names, containsAll(['Caro-Kann Defense', "King's Knight Opening"]));
    expect(names, isNot(contains('Ruy Lopez')));
    expect(
      book.familiesFrom(named("King's Knight Opening")).map((o) => o.name),
      contains('Ruy Lopez'),
    );
  });

  test('la ricerca ignora accenti e apostrofi e capisce l\'italiano', () {
    expect(book.search('kings indian').first.name, "King's Indian Attack");
    expect(
      book.search('maroczy caro').map((o) => o.name),
      contains('Caro-Kann Defense: Maróczy Variation'),
    );
    expect(book.search('spagnola').first.name, 'Ruy Lopez');
    expect(book.search('  '), isEmpty);
  });

  test('le mosse di una variante partono da dove si divide', () {
    final base = 'e4 c6 d4 d5'.split(' ');
    expect(movesAfter([...base, 'e5'], base), '3. e5');
    expect(movesAfter([...base, 'e5', 'Bf5'], base), '3. e5 Bf5');
    expect(movesAfter([...base, 'e5', 'Bf5'], [...base, 'e5']), '3...Bf5');
    expect(movesAfter(['e4', 'c6', 'Nc3'], base), '1. e4 c6 2. Nc3');
  });

  test('le varianti con scheda contano tutte le partite che ci passano', () {
    final studied = StudiedGames(
      username: 'io',
      white: PositionIndex([
        game('e4 c6 d4 d5 Nc3 dxe4 Nxe4 Bf5 Ng3', GameResult.win),
        game('e4 c6 d4 d5 exd5 cxd5 c4', GameResult.win),
      ]),
      black: PositionIndex(const []),
      book: book,
    );
    for (final name in [
      'Main Line',
      'Classical Variation',
      'Exchange Variation',
      'Panov Attack',
    ]) {
      expect(
        studied.countIn(named('Caro-Kann Defense: $name')),
        1,
        reason: name,
      );
    }
    expect(studied.countIn(named('Caro-Kann Defense')), 2);
  });

  test('una partita conta per variante e famiglia, con ogni ordine', () {
    final studied = StudiedGames(
      username: 'io',
      white: PositionIndex([
        game('e4 c6 d4 d5 e5 Bf5', GameResult.win),
        game('d4 c6 e4 d5 e5 h6', GameResult.loss),
        game('e4 c6 d4 d5 exd5 cxd5', GameResult.draw),
        game('e4 e5 a3', GameResult.win),
      ]),
      black: PositionIndex(const []),
      book: book,
    );
    final caro = studied.resultsIn(named('Caro-Kann Defense'));
    expect((caro.wins, caro.draws, caro.losses), (1, 1, 1));
    expect(studied.countIn(named('Caro-Kann Defense: Advance Variation')), 2);
    expect(studied.countIn(named('Caro-Kann Defense: Panov Attack')), 0);
    expect(
      studied.gamesIn(named('Caro-Kann Defense'), asWhite: false),
      isEmpty,
    );
  });
}
