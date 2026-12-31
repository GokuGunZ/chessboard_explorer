import 'dart:math';

import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_chess_board/flutter_chess_board.dart';

/// Rivede una partita mossa per mossa, partendo da [startKey].
class GameViewer extends StatefulWidget {
  final List<String> moves;
  final String startKey;
  final bool fromWhite;
  final String text; // sopra l'elenco delle mosse

  const GameViewer({
    super.key,
    required this.moves,
    this.startKey = initialPositionKey,
    this.fromWhite = true,
    this.text = '',
  });

  @override
  State<GameViewer> createState() => _GameViewerState();
}

class _GameViewerState extends State<GameViewer> {
  late final _keys = positionsOf(widget.moves);
  late int _current = max(0, _keys.indexOf(widget.startKey));
  late final _board = ChessBoardController.fromFEN(fenFromKey(_keys[_current]));

  @override
  void dispose() {
    _board.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    setState(() => _current = index);
    _board.loadFen(fenFromKey(_keys[index]));
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final last = _keys.length - 1;
    final moves = widget.moves;
    return Column(
      children: [
        ChessBoard(
          controller: _board,
          size: min(screen.width, screen.height * 0.5),
          enableUserMoves: false,
          boardOrientation: widget.fromWhite
              ? PlayerColor.white
              : PlayerColor.black,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Inizio',
              icon: const Icon(Icons.first_page),
              onPressed: _current == 0 ? null : () => _goTo(0),
            ),
            IconButton(
              tooltip: 'Mossa precedente',
              icon: const Icon(Icons.chevron_left),
              onPressed: _current == 0 ? null : () => _goTo(_current - 1),
            ),
            IconButton(
              tooltip: 'Mossa successiva',
              icon: const Icon(Icons.chevron_right),
              onPressed: _current == last ? null : () => _goTo(_current + 1),
            ),
            IconButton(
              tooltip: 'Fine',
              icon: const Icon(Icons.last_page),
              onPressed: _current == last ? null : () => _goTo(last),
            ),
          ],
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.text.isNotEmpty) Text(widget.text),
                const SizedBox(height: 8),
                Wrap(
                  children: [
                    for (var i = 0; i < moves.length; i++)
                      InkWell(
                        onTap: () => _goTo(i + 1),
                        child: Container(
                          color: _current == i + 1
                              ? Theme.of(context).colorScheme.primaryContainer
                              : null,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 8,
                          ),
                          child: Text(
                            i.isEven ? '${i ~/ 2 + 1}. ${moves[i]}' : moves[i],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
