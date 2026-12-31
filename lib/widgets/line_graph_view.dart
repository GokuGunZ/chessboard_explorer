import 'package:chessboard_explorer/helper/opening_study.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/widgets/mini_chessboard.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/material.dart';

const _board = 104.0;
const _node = Size(120, 148);
const _step = Size(190, 164);

/// Grafo dei filoni più giocati da una posizione: linee più spesse per le
/// mosse più frequenti, verdi o rosse se vanno meglio o peggio della media.
class LineGraphView extends StatefulWidget {
  final PositionIndex index;
  final String start;
  final bool flipped;
  final void Function(List<LineStep> path) onOpen;

  const LineGraphView({
    super.key,
    required this.index,
    required this.start,
    required this.onOpen,
    this.flipped = false,
  });

  @override
  State<LineGraphView> createState() => _LineGraphViewState();
}

class _LineGraphViewState extends State<LineGraphView> {
  final _view = TransformationController();
  late final _levels = buildLineGraph(widget.index, widget.start);
  late final _average = ResultCount.of(widget.index.games).score;
  bool _centered = false;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _levels.map((l) => l.length).reduce((a, b) => a > b ? a : b);
    final size = Size(_levels.length * _step.width, rows * _step.height);
    Offset center(GraphNode n) => Offset(
      n.level * _step.width + _node.width / 2 + 8,
      size.height / 2 + n.row * _step.height,
    );

    return LayoutBuilder(
      builder: (_, constraints) {
        if (!_centered) {
          // Si parte dalla posizione corrente, a metà altezza
          _centered = true;
          _view.value = Matrix4.translationValues(
            0,
            (constraints.maxHeight - size.height) / 2,
            0,
          );
        }
        return InteractiveViewer(
          transformationController: _view,
          constrained: false,
          boundaryMargin: const EdgeInsets.all(400),
          minScale: 0.2,
          maxScale: 3,
          child: SizedBox.fromSize(
            size: size,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _EdgePainter(
                      _levels,
                      center,
                      _average,
                      Theme.of(context).colorScheme,
                    ),
                  ),
                ),
                for (final node in _levels.expand((l) => l))
                  Positioned.fromRect(
                    rect: Rect.fromCenter(
                      center: center(node),
                      width: _node.width,
                      height: _node.height,
                    ),
                    child: _GraphNodeCard(
                      node: node,
                      average: _average,
                      flipped: widget.flipped,
                      onTap: node.level == 0
                          ? null
                          : () => widget.onOpen(node.path),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _GraphNodeCard extends StatelessWidget {
  final GraphNode node;
  final double average;
  final bool flipped;
  final VoidCallback? onTap;

  const _GraphNodeCard({
    required this.node,
    required this.average,
    required this.flipped,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(color: scoreColor(node.results, average), width: 3),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          MiniChessboard(
            fen: fenFromKey(node.key),
            size: _board,
            flipped: flipped,
          ),
          FittedBox(
            child: Text(
              scoreLabel(node.results),
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ],
      ),
    ),
  );
}

class _EdgePainter extends CustomPainter {
  final List<List<GraphNode>> levels;
  final Offset Function(GraphNode) center;
  final double average;
  final ColorScheme colors;

  _EdgePainter(this.levels, this.center, this.average, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    final total = levels.first.first.results.total;
    final labels = <(Offset, String)>[];
    for (final node in levels.expand((l) => l)) {
      for (final edge in node.incoming) {
        final from = center(edge.from) + Offset(_node.width / 2, 0);
        final to = center(node) - Offset(_node.width / 2, 0);
        final middle = (from.dx + to.dx) / 2;
        canvas.drawPath(
          Path()
            ..moveTo(from.dx, from.dy)
            ..cubicTo(middle, from.dy, middle, to.dy, to.dx, to.dy),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 + 8 * edge.move.games.length / total
            ..color = scoreColor(
              edge.move.results,
              average,
            ).withValues(alpha: 0.7),
        );
        labels.add((Offset.lerp(from, to, 0.6)!, edge.move.san));
      }
    }
    // Le mosse sopra tutte le linee
    for (final (position, san) in labels) {
      final text = TextPainter(
        text: TextSpan(
          text: san,
          style: TextStyle(
            color: colors.onSurface,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final box = Rect.fromCenter(
        center: position,
        width: text.width + 8,
        height: text.height + 2,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(4)),
        Paint()..color = colors.surface.withValues(alpha: 0.9),
      );
      text.paint(canvas, box.topLeft + const Offset(4, 1));
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) =>
      old.levels != levels || old.colors != colors;
}
