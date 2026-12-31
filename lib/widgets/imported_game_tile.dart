import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/studied_games.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:chessboard_explorer/screens/imported_game_screen.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/material.dart';

/// Una partita importata: si apre dalla posizione [startKey].
class ImportedGameTile extends StatelessWidget {
  final ImportedGame game;
  final StudiedGames studied;
  final String startKey;

  const ImportedGameTile({
    super.key,
    required this.game,
    required this.studied,
    this.startKey = initialPositionKey,
  });

  @override
  Widget build(BuildContext context) {
    final opponent = game.opponent.isEmpty ? studied.opponent : game.opponent;
    final opening = studied.openingOf(game)?.name ?? game.opening;
    return ListTile(
      dense: true,
      leading: Icon(Icons.circle, size: 14, color: resultColor(game.result)),
      minLeadingWidth: 14,
      title: Text(
        '${resultLabel(game.result)}'
        '${studied.opponent.isEmpty && opponent.isNotEmpty ? ' contro $opponent' : ''}, '
        '${formatDate(game.playedAt)}'
        '${game.timeClass.isEmpty ? '' : ', ${game.timeClass}'}',
      ),
      subtitle: opening.isEmpty ? null : Text(opening),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ImportedGameScreen(
            game: game,
            username: studied.username,
            opponent: opponent.isEmpty ? 'Avversario' : opponent,
            opening: opening,
            startKey: startKey,
          ),
        ),
      ),
    );
  }
}
