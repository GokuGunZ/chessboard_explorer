import 'package:chess_vectors_flutter/chess_vectors_flutter.dart';
import 'package:flutter/material.dart';

/// Una scacchiera minimal solo per visualizzare una posizione.
/// Non gestisce logica di mosse, è solo rendering statico.
class MiniChessboard extends StatelessWidget {
  final String fen;
  final double size;
  final Color? highlightColor;
  final bool flipped; // vista dal Nero
  final Set<int> squares; // case accese, da a8 (0) a h1 (63)

  const MiniChessboard({
    super.key,
    required this.fen,
    this.size = 60,
    this.highlightColor,
    this.flipped = false,
    this.squares = const {},
  });

  @override
  Widget build(BuildContext context) {
    final pieces = _fenToBoard(fen);
    final squareSize = size / 8;

    return Container(
      width: size,
      height: size,
      decoration: highlightColor != null
          ? BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: highlightColor!,
                  blurRadius: 12,
                  spreadRadius: 4,
                ),
              ],
            )
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(8, (rank) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(8, (file) {
              final isLightSquare = (rank + file).isEven;
              final piece = flipped
                  ? pieces[7 - rank][7 - file]
                  : pieces[rank][file];

              return Container(
                width: squareSize,
                height: squareSize,
                color:
                    squares.contains(
                      flipped ? 63 - rank * 8 - file : rank * 8 + file,
                    )
                    ? (isLightSquare ? Colors.amber[300] : Colors.amber[700])
                    : (isLightSquare ? Colors.brown[200] : Colors.brown[700]),
                child: piece == null ? null : _piece(piece, squareSize),
              );
            }),
          );
        }),
      ),
    );
  }

  /// Converte il FEN in una matrice 8x8 di lettere, maiuscole per il Bianco.
  List<List<String?>> _fenToBoard(String fen) {
    final board = List.generate(8, (_) => List<String?>.filled(8, null));
    final rows = fen.split(' ')[0].split('/');
    for (int rank = 0; rank < 8; rank++) {
      int file = 0;
      for (final char in rows[rank].split('')) {
        final empty = int.tryParse(char);
        if (empty != null) {
          file += empty;
        } else {
          board[rank][file++] = char;
        }
      }
    }
    return board;
  }

  /// Gli stessi disegni della scacchiera grande.
  static Widget _piece(String letter, double size) => switch (letter) {
    'P' => WhitePawn(size: size),
    'R' => WhiteRook(size: size),
    'N' => WhiteKnight(size: size),
    'B' => WhiteBishop(size: size),
    'Q' => WhiteQueen(size: size),
    'K' => WhiteKing(size: size),
    'p' => BlackPawn(size: size),
    'r' => BlackRook(size: size),
    'n' => BlackKnight(size: size),
    'b' => BlackBishop(size: size),
    'q' => BlackQueen(size: size),
    _ => BlackKing(size: size),
  };
}
