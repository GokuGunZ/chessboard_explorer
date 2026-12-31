import 'dart:math';

import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_chess_board/flutter_chess_board.dart';

/// Rivede una partita importata mossa per mossa.
class ImportedGameScreen extends StatefulWidget {
  final ImportedGame game;
  final String username;
  final String opponent;
  final String opening;
  final String startKey; // posizione da cui aprire la partita

  const ImportedGameScreen({
    super.key,
    required this.game,
    required this.username,
    required this.opponent,
    required this.opening,
    this.startKey = initialPositionKey,
  });

  @override
  State<ImportedGameScreen> createState() => _ImportedGameScreenState();
}

class _ImportedGameScreenState extends State<ImportedGameScreen> {
  late final _keys = positionsOf(widget.game.moves);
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

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: widget.game.url));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Link copiato')));
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final screen = MediaQuery.sizeOf(context);
    final last = _keys.length - 1;
    String player(String name, int? rating) =>
        rating == null ? name : '$name ($rating)';
    final me = player(widget.username, game.userRating);
    final other = player(widget.opponent, game.opponentRating);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${resultLabel(game.result)}, ${formatDate(game.playedAt)}',
        ),
        actions: [
          IconButton(
            tooltip: 'Copia il link alla partita',
            icon: const Icon(Icons.link),
            onPressed: _copyLink,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              game.userIsWhite ? '$me - $other' : '$other - $me',
              textAlign: TextAlign.center,
            ),
          ),
          ChessBoard(
            controller: _board,
            size: min(screen.width, screen.height * 0.5),
            enableUserMoves: false,
            boardOrientation: game.userIsWhite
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
                  if (widget.opening.isNotEmpty) Text(widget.opening),
                  const SizedBox(height: 8),
                  Wrap(
                    children: [
                      for (var i = 0; i < game.moves.length; i++)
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
                              i.isEven
                                  ? '${i ~/ 2 + 1}. ${game.moves[i]}'
                                  : game.moves[i],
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
      ),
    );
  }
}
