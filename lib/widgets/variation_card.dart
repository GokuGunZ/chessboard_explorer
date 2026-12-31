import 'package:chessboard_explorer/helper/opening_explorer.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/widgets/mini_chessboard.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/material.dart';

/// Una variante con la sua scacchiera: la prossima mossa in grassetto, le
/// eventuali altre dopo, e accese le case dell'ultima.
class VariationCard extends StatelessWidget {
  final Variation variation;
  final double boardSize;
  final bool flipped;
  final bool highlighted; // ramo attivo
  final ResultCount? results;
  final VoidCallback? onTap;
  final bool compact; // nel grafo: testi su una riga

  const VariationCard({
    super.key,
    required this.variation,
    required this.boardSize,
    required this.onTap,
    this.flipped = false,
    this.highlighted = false,
    this.results,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final results = this.results;
    final labels = variation.labels;
    final card = Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: highlighted ? colors.primaryContainer : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: highlighted ? colors.primary : colors.outlineVariant,
          width: highlighted ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                variation.opening?.shortName ?? 'Senza nome',
                maxLines: compact ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: compact ? 11 : 14),
              ),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: labels.first,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if (labels.length > 1)
                      TextSpan(text: ' ${labels.skip(1).join(' ')}'),
                  ],
                ),
                maxLines: compact ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: compact ? 11 : 13),
              ),
              const SizedBox(height: 4),
              RepaintBoundary(
                child: MiniChessboard(
                  fen: fenFromKey(variation.key),
                  size: boardSize,
                  flipped: flipped,
                  squares: variation.squares,
                ),
              ),
              if (!compact && results != null && results.total > 0) ...[
                const SizedBox(height: 4),
                Text(scoreLabel(results), style: const TextStyle(fontSize: 11)),
                const SizedBox(height: 4),
                ResultBar(results: results),
              ],
            ],
          ),
        ),
      ),
    );
    // Nel grafo i nodi hanno altezza fissa
    return compact ? MediaQuery.withNoTextScaling(child: card) : card;
  }
}
