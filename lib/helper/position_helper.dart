import 'package:chess/chess.dart' as ch;

/// Posizione iniziale, nel formato restituito da [positionKey].
const initialPositionKey =
    'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq -';

/// Identifica una posizione dal FEN senza i contatori delle mosse, così la
/// stessa posizione raggiunta con un altro ordine di mosse coincide.
/// La casa di en passant resta solo se un pedone può arrivarci.
String positionKey(String fen) {
  final parts = fen.split(' ');
  final enPassant = _pawnCanReach(parts[0], parts[1], parts[3])
      ? parts[3]
      : '-';
  return '${parts[0]} ${parts[1]} ${parts[2]} $enPassant';
}

/// FEN completo di una posizione, da caricare su una scacchiera.
String fenFromKey(String key) => '$key 0 1';

bool _pawnCanReach(String board, String turn, String square) {
  if (square == '-') return false;
  final file = square.codeUnitAt(0) - 'a'.codeUnitAt(0);
  final row = board.split('/')[turn == 'w' ? 3 : 4];
  final cells = row.replaceAllMapped(
    RegExp(r'\d'),
    (m) => '.' * int.parse(m[0]!),
  );
  final pawn = turn == 'w' ? 'P' : 'p';
  return (file > 0 && cells[file - 1] == pawn) ||
      (file < 7 && cells[file + 1] == pawn);
}

/// Mosse SAN della linea principale di un PGN.
List<String> movesFromPgn(String pgn) {
  final text = pgn
      .replaceAll(RegExp(r'^\s*\[.*\]\s*$', multiLine: true), ' ')
      .replaceAll(RegExp(r'\{[^}]*\}'), ' ')
      .replaceAll(RegExp(r'\$\d+'), ' ')
      .replaceAll(RegExp(r'\d+\.+'), ' ');
  const results = {'1-0', '0-1', '1/2-1/2', '*'};
  return text
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty && !results.contains(t))
      .toList();
}

final _san = RegExp(
  r'^([KQRBN])?([a-h])?([1-8])?x?([a-h][1-8])(?:=?([QRBN]))?$',
);

/// Gioca una mossa SAN su [game]. Restituisce false se non è legale.
/// Più rapida di `game.move(san)`, che ricalcola la notazione di ogni mossa.
bool playSan(ch.Chess game, String san) {
  final clean = san.replaceAll(RegExp(r'[+#?!]+$'), '').replaceAll('0', 'O');
  final us = game.turn;
  final candidates = game.generate_moves({'legal': false});

  bool Function(ch.Move) matches;
  if (clean == 'O-O' || clean == 'O-O-O') {
    final flag = clean == 'O-O'
        ? ch.Chess.BITS_KSIDE_CASTLE
        : ch.Chess.BITS_QSIDE_CASTLE;
    matches = (m) => m.flags & flag != 0;
  } else {
    final match = _san.firstMatch(clean);
    if (match == null) return false;
    final piece = (match[1] ?? 'P').toLowerCase();
    final promotion = match[5]?.toLowerCase();
    matches = (m) {
      final from = m.fromAlgebraic;
      return m.piece.toLowerCase() == piece &&
          m.toAlgebraic == match[4] &&
          m.promotion?.toLowerCase() == promotion &&
          (match[2] == null || from[0] == match[2]) &&
          (match[3] == null || from[1] == match[3]) &&
          m.flags & (ch.Chess.BITS_KSIDE_CASTLE | ch.Chess.BITS_QSIDE_CASTLE) ==
              0;
    };
  }

  for (final move in candidates.where(matches)) {
    game.make_move(move);
    if (!game.king_attacked(us)) return true;
    game.undo_move();
  }
  return false;
}

/// Posizioni attraversate da una partita, compresa quella di partenza.
/// Lancia [FormatException] se una mossa non è legale.
List<String> positionsOf(
  List<String> moves, {
  String from = initialPositionKey,
}) {
  final game = ch.Chess.fromFEN(fenFromKey(from));
  final keys = [from];
  for (final san in moves) {
    if (!playSan(game, san)) throw FormatException('Mossa non valida', san);
    keys.add(positionKey(game.fen));
  }
  return keys;
}

/// Le case cambiate fra due posizioni consecutive, da a8 (0) a h1 (63):
/// partenza e arrivo del pezzo mosso, più la torre se è un arrocco.
Set<int> changedSquares(String before, String after) {
  String cells(String key) => key
      .split(' ')[0]
      .replaceAll('/', '')
      .replaceAllMapped(RegExp(r'\d'), (m) => '.' * int.parse(m[0]!));
  final a = cells(before), b = cells(after);
  return {
    for (var i = 0; i < 64; i++)
      if (a[i] != b[i]) i,
  };
}

/// Notazione della mossa legale che porta da una posizione a un'altra.
String? sanBetween(String fromKey, String toKey) {
  final game = ch.Chess.fromFEN(fenFromKey(fromKey));
  for (final move in game.generate_moves()) {
    game.make_move(move);
    final reached = positionKey(game.fen) == toKey;
    game.undo_move();
    if (reached) return game.move_to_san(move);
  }
  return null;
}

/// Mossa in notazione UCI come la scrive Lichess: l'arrocco è il re che va
/// sulla propria torre, "e1h1".
String _uci(ch.Move move) {
  final from = move.fromAlgebraic;
  if (move.flags & ch.Chess.BITS_KSIDE_CASTLE != 0) return '${from}h${from[1]}';
  if (move.flags & ch.Chess.BITS_QSIDE_CASTLE != 0) return '${from}a${from[1]}';
  return '$from${move.toAlgebraic}${move.promotion?.toLowerCase() ?? ''}';
}

/// La mossa legale che porta da una posizione a un'altra, in notazione UCI.
String? uciBetween(String fromKey, String toKey) {
  final game = ch.Chess.fromFEN(fenFromKey(fromKey));
  for (final move in game.generate_moves()) {
    game.make_move(move);
    final reached = positionKey(game.fen) == toKey;
    game.undo_move();
    if (reached) return _uci(move);
  }
  return null;
}

/// Notazione SAN di una mossa UCI nella posizione data.
String? sanOfUci(String key, String uci) {
  final game = ch.Chess.fromFEN(fenFromKey(key));
  for (final move in game.generate_moves()) {
    if (_uci(move) == uci) return game.move_to_san(move);
  }
  return null;
}

/// Mosse numerate una per una, a partire dalla semimossa [ply]:
/// "3...Nf6", "4. e5".
List<String> numberedFrom(int ply, List<String> moves) => [
  for (var i = ply; i < ply + moves.length; i++)
    i.isEven
        ? '${i ~/ 2 + 1}. ${moves[i - ply]}'
        : i == ply
        ? '${i ~/ 2 + 1}...${moves[i - ply]}'
        : moves[i - ply],
];

/// Mosse numerate: "1. e4 e5 2. Nf3".
String numberedMoves(List<String> moves) => [
  for (var i = 0; i < moves.length; i++)
    i.isEven ? '${i ~/ 2 + 1}. ${moves[i]}' : moves[i],
].join(' ');
