import 'package:chessboard_explorer/helper/game_collection_storage.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:flutter/foundation.dart';

/// Oltre questo numero di partite si studiano solo le prime 20 mosse.
const manyGames = 500;
const openingPlies = 40;

typedef _Indexes = ({PositionIndex white, PositionIndex black});

_Indexes _buildIndexes(List<String> months) {
  final games = decodeGames(months);
  final maxPlies = games.length > manyGames ? openingPlies : null;
  return (
    white: PositionIndex(games.where((g) => g.userIsWhite), maxPlies: maxPlies),
    black: PositionIndex(
      games.where((g) => !g.userIsWhite),
      maxPlies: maxPlies,
    ),
  );
}

/// Le partite importate di un giocatore, con l'apertura riconosciuta dalle
/// posizioni e non dall'ordine delle mosse.
class StudiedGames {
  final String username;
  final String opponent; // vuoto se gli avversari sono tanti
  final PositionIndex white;
  final PositionIndex black;
  final OpeningBook book;

  final _openings = Map<ImportedGame, Opening>.identity();
  final _whiteGames = <Opening, List<ImportedGame>>{};
  final _blackGames = <Opening, List<ImportedGame>>{};

  StudiedGames({
    required this.username,
    this.opponent = '',
    required this.white,
    required this.black,
    required this.book,
  }) {
    _recognize(white, _whiteGames);
    _recognize(black, _blackGames);
  }

  static Future<StudiedGames> load(List<GameCollection> collections) async {
    final months = [for (final c in collections) ...await loadRawGames(c)];
    final book = await OpeningBook.load();
    final indexes = await compute(_buildIndexes, months);
    return StudiedGames(
      username: collections.first.username,
      opponent: collections.length == 1 ? collections.first.opponent : '',
      white: indexes.white,
      black: indexes.black,
      book: book,
    );
  }

  /// L'apertura di una partita è l'ultima posizione con un nome che incontra.
  void _recognize(
    PositionIndex index,
    Map<Opening, List<ImportedGame>> byOpening,
  ) {
    final last = Map<ImportedGame, int>.identity();
    for (final MapEntry(key: position, value: opening)
        in book.byPosition.entries) {
      for (final (game, ply) in index.arrivalsAt(position)) {
        if (ply > (last[game] ?? -1)) {
          last[game] = ply;
          _openings[game] = opening;
        }
      }
    }
    for (final game in index.games) {
      // Ogni partita conta anche per la variante e la famiglia sopra
      for (Opening? o = _openings[game]; o != null; o = o.parent) {
        byOpening.putIfAbsent(o, () => []).add(game);
      }
    }
    // Le varianti con una scheda contano tutte le partite che passano dalla
    // loro posizione, anche se poi prendono il nome di un'altra variante
    for (final sheet in book.sheets) {
      final opening = book.byName(sheet.opening)!;
      if (opening.parent == null) continue;
      final found = Set<ImportedGame>.identity()
        ..addAll(byOpening[opening] ?? const [])
        ..addAll(index.gamesAt(positionsOf(sheet.moves).last));
      if (found.isEmpty) continue;
      byOpening[opening] = index.games.where(found.contains).toList();
    }
  }

  bool get isEmpty => white.games.isEmpty && black.games.isEmpty;

  PositionIndex index({required bool asWhite}) => asWhite ? white : black;

  Opening? openingOf(ImportedGame game) => _openings[game];

  List<ImportedGame> gamesIn(Opening opening, {required bool asWhite}) =>
      (asWhite ? _whiteGames : _blackGames)[opening] ?? const [];

  int countIn(Opening opening) =>
      gamesIn(opening, asWhite: true).length +
      gamesIn(opening, asWhite: false).length;

  /// Risultati con i due colori insieme.
  ResultCount resultsIn(Opening opening) => ResultCount.of([
    ...gamesIn(opening, asWhite: true),
    ...gamesIn(opening, asWhite: false),
  ]);
}
