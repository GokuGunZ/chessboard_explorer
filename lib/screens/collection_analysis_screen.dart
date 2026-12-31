import 'dart:math';

import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:chessboard_explorer/screens/imported_game_screen.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_chess_board/flutter_chess_board.dart';

typedef _Indexes = ({PositionIndex white, PositionIndex black});

_Indexes _buildIndexes(List<ImportedGame> games) => (
  white: PositionIndex(games.where((g) => g.userIsWhite)),
  black: PositionIndex(games.where((g) => !g.userIsWhite)),
);

/// Mosse giocate in ogni posizione contro un avversario, con i risultati.
class CollectionAnalysisScreen extends StatefulWidget {
  final GameCollection collection;

  const CollectionAnalysisScreen({super.key, required this.collection});

  @override
  State<CollectionAnalysisScreen> createState() =>
      _CollectionAnalysisScreenState();
}

class _CollectionAnalysisScreenState extends State<CollectionAnalysisScreen> {
  final _board = ChessBoardController();
  late final Future<_Indexes> _indexes = compute(
    _buildIndexes,
    widget.collection.games,
  );
  late bool _asWhite = widget.collection.games.any((g) => g.userIsWhite);

  // Percorso dalla posizione iniziale: _keys ha un elemento in più di _moves
  final _keys = [initialPositionKey];
  final _moves = <String>[];

  @override
  void dispose() {
    _board.dispose();
    super.dispose();
  }

  void _show() => _board.loadFen(fenFromKey(_keys.last));

  void _play(String san, String nextKey) {
    setState(() {
      _moves.add(san);
      _keys.add(nextKey);
    });
    _show();
  }

  /// Mossa fatta trascinando un pezzo.
  void _onBoardMove() {
    final key = positionKey(_board.getFen());
    final san = sanBetween(_keys.last, key);
    if (san != null) _play(san, key);
  }

  void _backTo(int length) {
    setState(() {
      _moves.length = length;
      _keys.length = length + 1;
    });
    _show();
  }

  void _setColor(bool white) {
    setState(() => _asWhite = white);
    _backTo(0);
  }

  Widget _moveTile(PlayedMove move) => ListTile(
    title: Row(
      children: [
        Text(move.san, style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            '${move.results.total} '
            '${move.results.total == 1 ? 'partita' : 'partite'}, '
            'punti ${(move.results.score * 100).round()}%',
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ],
    ),
    subtitle: ResultBar(results: move.results),
    onTap: () => _play(move.san, move.nextKey),
  );

  Widget _gameTile(ImportedGame game) => ListTile(
    dense: true,
    leading: Icon(Icons.circle, size: 14, color: resultColor(game.result)),
    minLeadingWidth: 14,
    title: Text(
      '${resultLabel(game.result)}, ${formatDate(game.playedAt)}'
      '${game.timeClass.isEmpty ? '' : ', ${game.timeClass}'}',
    ),
    subtitle: game.opening.isEmpty ? null : Text(game.opening),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ImportedGameScreen(
          game: game,
          username: widget.collection.username,
          opponent: widget.collection.opponent,
          startKey: _keys.last,
        ),
      ),
    ),
  );

  Widget _content(PositionIndex index) {
    final moves = index.movesAt(_keys.last);
    final games = index.gamesAt(_keys.last);
    final userToMove = _keys.last.split(' ')[1] == (_asWhite ? 'w' : 'b');
    final heading = Theme.of(context).textTheme.titleSmall;
    Widget title(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(text, style: heading),
    );

    if (games.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Nessuna partita importata passa da questa posizione.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    // Le partite possono essere centinaia: si costruiscono solo le visibili
    return ListView.builder(
      key: ValueKey(_keys.last), // ogni posizione riparte dall'alto
      itemCount: moves.length + games.length + 2,
      itemBuilder: (_, i) {
        if (i == 0) {
          return title(
            moves.isEmpty
                ? 'Le partite finiscono qui'
                : userToMove
                ? 'Le tue mosse'
                : 'Le mosse di ${widget.collection.opponent}',
          );
        }
        if (i <= moves.length) return _moveTile(moves[i - 1]);
        if (i == moves.length + 1) {
          return title('Partite in questa posizione: ${games.length}');
        }
        return _gameTile(games[i - moves.length - 2]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Scaffold(
      appBar: AppBar(title: Text('Contro ${widget.collection.opponent}')),
      body: Column(
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Io col Bianco')),
              ButtonSegment(value: false, label: Text('Io col Nero')),
            ],
            selected: {_asWhite},
            onSelectionChanged: (s) => _setColor(s.first),
          ),
          const SizedBox(height: 8),
          ChessBoard(
            controller: _board,
            size: min(screen.width, screen.height * 0.42),
            boardOrientation: _asWhite ? PlayerColor.white : PlayerColor.black,
            onMove: _onBoardMove,
          ),
          Row(
            children: [
              IconButton(
                tooltip: 'Posizione iniziale',
                icon: const Icon(Icons.first_page),
                onPressed: _moves.isEmpty ? null : () => _backTo(0),
              ),
              IconButton(
                tooltip: 'Mossa precedente',
                icon: const Icon(Icons.chevron_left),
                onPressed: _moves.isEmpty
                    ? null
                    : () => _backTo(_moves.length - 1),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Text(numberedMoves(_moves)),
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
          const Divider(height: 1),
          Expanded(
            child: FutureBuilder(
              future: _indexes,
              builder: (_, snapshot) {
                if (snapshot.hasError) {
                  debugPrint('Errore nelle statistiche: ${snapshot.error}');
                  return const Center(
                    child: Text('Impossibile calcolare le statistiche'),
                  );
                }
                final indexes = snapshot.data;
                return indexes == null
                    ? const Center(child: CircularProgressIndicator())
                    : _content(_asWhite ? indexes.white : indexes.black);
              },
            ),
          ),
        ],
      ),
    );
  }
}
