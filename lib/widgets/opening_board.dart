import 'package:chessboard_explorer/helper/opening_explorer.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:flutter/material.dart';

/// Le frecce per muoversi nel percorso, con le mosse fatte in grassetto e il
/// resto del ramo attivo in grigio.
class ExplorerNavigation extends StatelessWidget {
  final OpeningExplorer explorer;
  final VoidCallback onFlip;

  const ExplorerNavigation({
    super.key,
    required this.explorer,
    required this.onFlip,
  });

  @override
  Widget build(BuildContext context) {
    final current = explorer.current;
    final played = numberedMoves(explorer.moves.take(current).toList());
    final whole = numberedMoves(explorer.moves);
    return Row(
      children: [
        IconButton(
          tooltip: 'Posizione iniziale',
          icon: const Icon(Icons.first_page),
          onPressed: current == 0 ? null : () => explorer.goTo(0),
        ),
        IconButton(
          tooltip: 'Mossa precedente',
          icon: const Icon(Icons.chevron_left),
          onPressed: current == 0 ? null : () => explorer.goTo(current - 1),
        ),
        IconButton(
          tooltip: 'Mossa successiva',
          icon: const Icon(Icons.chevron_right),
          onPressed: explorer.atEnd ? null : () => explorer.goTo(current + 1),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: played,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(
                    text: whole.substring(played.length),
                    style: TextStyle(color: Theme.of(context).disabledColor),
                  ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Gira la scacchiera',
          icon: const Icon(Icons.swap_vert),
          onPressed: onFlip,
        ),
      ],
    );
  }
}
