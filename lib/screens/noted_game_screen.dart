import 'package:chessboard_explorer/helper/noted_games.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/models/noted_game.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:chessboard_explorer/widgets/game_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Una partita nota, dalla posizione dell'apertura che si sta studiando.
class NotedGameScreen extends StatefulWidget {
  final NotedGame game;
  final OpeningBook book;
  final String startKey;
  final bool canAdd; // partita dei maestri, non ancora fra le note

  const NotedGameScreen({
    super.key,
    required this.game,
    required this.book,
    this.startKey = initialPositionKey,
    this.canAdd = false,
  });

  @override
  State<NotedGameScreen> createState() => _NotedGameScreenState();
}

class _NotedGameScreenState extends State<NotedGameScreen> {
  late bool _canAdd = widget.canAdd;

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _add() async {
    setState(() => _canAdd = false);
    final added = await addNotedGame(widget.game);
    if (mounted) _say(added ? 'Aggiunta alle partite note' : 'C\'era già');
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: widget.game.source));
    if (mounted) _say('Link copiato');
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final opening = game.openingIn(widget.book);
    return Scaffold(
      appBar: AppBar(
        title: Text(game.players, style: const TextStyle(fontSize: 16)),
        actions: [
          if (_canAdd)
            IconButton(
              tooltip: 'Aggiungi alle partite note',
              icon: const Icon(Icons.star_border),
              onPressed: _add,
            ),
          if (game.source.isNotEmpty)
            IconButton(
              tooltip: 'Copia il link alla fonte',
              icon: const Icon(Icons.link),
              onPressed: _copyLink,
            ),
        ],
      ),
      body: GameViewer(
        moves: game.moves,
        startKey: widget.startKey,
        text: [
          game.details,
          if (opening != null) opening.name,
          if (game.text.isNotEmpty) game.text,
        ].join('\n'),
      ),
    );
  }
}
