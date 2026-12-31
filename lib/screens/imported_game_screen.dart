import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:chessboard_explorer/widgets/game_viewer.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
          Expanded(
            child: GameViewer(
              moves: game.moves,
              startKey: widget.startKey,
              fromWhite: game.userIsWhite,
              text: widget.opening,
            ),
          ),
        ],
      ),
    );
  }
}
