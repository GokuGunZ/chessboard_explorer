import 'dart:math';

import 'package:chessboard_explorer/helper/opening_explorer.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/widgets/mini_chessboard.dart';
import 'package:chessboard_explorer/widgets/opening_board.dart';
import 'package:chessboard_explorer/widgets/variation_card.dart';
import 'package:flutter/material.dart';

const _board = 104.0;
const _node = Size(118, 158);
const _step = Size(130, 204);
const _shown = 8; // strade mostrate prima di "Altre"

/// Il percorso esplorato come grafo di scacchiere: ogni livello mostra anche le
/// strade non prese, l'ultimo quelle che si possono prendere adesso.
class OpeningGraphScreen extends StatefulWidget {
  final OpeningExplorer explorer;
  final bool flipped;

  const OpeningGraphScreen({
    super.key,
    required this.explorer,
    required this.flipped,
  });

  @override
  State<OpeningGraphScreen> createState() => _OpeningGraphScreenState();
}

/// Un nodo già collocato: la colonna 0 è quella del percorso.
class _Placed {
  final ExploredLayer layer;
  final Variation? variation; // null = "Altre"
  final int row;
  final int column;
  final int hidden;

  const _Placed(
    this.layer,
    this.variation,
    this.row,
    this.column, [
    this.hidden = 0,
  ]);
}

class _OpeningGraphScreenState extends State<OpeningGraphScreen>
    with SingleTickerProviderStateMixin {
  OpeningExplorer get _explorer => widget.explorer;

  final _view = TransformationController();
  late final AnimationController _moving;
  Matrix4Tween? _tween;
  Size? _viewport;
  (int, int)? _shape;

  late bool _flipped = widget.flipped;
  final _expanded = <String>{}; // posizioni di cui si vedono tutte le strade

  @override
  void initState() {
    super.initState();
    _moving = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    )..addListener(_moveView);
  }

  @override
  void dispose() {
    _moving.dispose();
    _view.dispose();
    super.dispose();
  }

  void _moveView() => _view.value = _tween!.transform(
    Curves.easeInOut.transform(_moving.value),
  );

  /// Porta al centro la posizione corrente, con le sue varianti sotto.
  void _center(Size viewport, int columns, int rows) {
    final x = columns * _step.width + _step.width / 2;
    final y = (rows - 2) * _step.height;
    final target = Matrix4.translationValues(
      viewport.width / 2 - x,
      max(0, viewport.height - 2 * _step.height) / 2 - y,
      0,
    );
    if (_viewport == null) {
      _view.value = target;
    } else {
      _tween = Matrix4Tween(begin: _view.value.clone(), end: target);
      _moving.forward(from: 0);
    }
    _viewport = viewport;
  }

  List<_Placed> _place(List<ExploredLayer> layers) => [
    for (final (i, layer) in layers.indexed)
      ...() {
        final key = _explorer.keyAt(layer.from);
        final all = layer.variations;
        final visible = _expanded.contains(key)
            ? all
            : all.take(_shown).toList();
        // Il percorso al centro, le altre strade alternate ai lati
        int column(int n) => n.isOdd ? (n + 1) ~/ 2 : -n ~/ 2;
        return [
          for (final (n, v) in visible.indexed)
            _Placed(layer, v, i + 1, column(n)),
          if (visible.length < all.length)
            _Placed(
              layer,
              null,
              i + 1,
              column(visible.length),
              all.length - visible.length,
            ),
        ];
      }(),
  ];

  void _choose(_Placed node) {
    final layer = node.layer;
    if (node.variation == layer.chosen) {
      return _explorer.goTo(layer.chosenPly!);
    }
    _explorer.follow(node.variation!);
  }

  Widget _nodeCard(_Placed node, bool isCurrent) {
    final variation = node.variation;
    if (variation == null) {
      return Center(
        child: OutlinedButton(
          onPressed: () =>
              setState(() => _expanded.add(_explorer.keyAt(node.layer.from))),
          child: Text('Altre ${node.hidden}'),
        ),
      );
    }
    final chosen = variation == node.layer.chosen;
    final active =
        node.layer.chosen == null &&
        variation.opening == _explorer.activeVariation;
    return Opacity(
      opacity: chosen || node.layer.chosen == null ? 1 : 0.65,
      child: VariationCard(
        variation: variation,
        boardSize: _board,
        flipped: _flipped,
        highlighted: chosen || active,
        compact: true,
        onTap: isCurrent ? null : () => _choose(node),
      ),
    );
  }

  Widget _graph() {
    final layers = _explorer.layers;
    final nodes = _place(layers);
    final colors = Theme.of(context).colorScheme;
    // Tante colonne per lato quante ne servono al livello più largo
    final columns = nodes.fold(2, (m, n) => max(m, n.column.abs()));
    final rows = layers.length + 1;
    final size = Size((2 * columns + 1) * _step.width, rows * _step.height);
    Offset topLeft(int row, int column) => Offset(
      (column + columns) * _step.width + (_step.width - _node.width) / 2,
      row * _step.height,
    );

    return LayoutBuilder(
      builder: (_, constraints) {
        final shape = (columns, rows);
        if (_shape != shape || _viewport != constraints.biggest) {
          _shape = shape;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _center(constraints.biggest, columns, rows);
          });
        }
        return InteractiveViewer(
          transformationController: _view,
          constrained: false,
          boundaryMargin: const EdgeInsets.all(600),
          minScale: 0.2,
          maxScale: 3,
          child: SizedBox.fromSize(
            size: size,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _EdgePainter([
                      for (final node in nodes)
                        (
                          from:
                              topLeft(node.row - 1, 0) +
                              Offset(_node.width / 2, _node.height),
                          to:
                              topLeft(node.row, node.column) +
                              Offset(_node.width / 2, 0),
                          chosen:
                              node.variation != null &&
                              node.variation == node.layer.chosen,
                        ),
                    ], colors),
                  ),
                ),
                Positioned.fromRect(
                  rect: topLeft(0, 0) & _node,
                  child: Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: _explorer.current == 0
                          ? null
                          : () => _explorer.goTo(0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          const Text('Inizio', style: TextStyle(fontSize: 11)),
                          MiniChessboard(
                            fen: fenFromKey(initialPositionKey),
                            size: _board,
                            flipped: _flipped,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                for (final node in nodes)
                  AnimatedPositioned(
                    key: ValueKey((node.row, node.variation?.key)),
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeInOut,
                    left: topLeft(node.row, node.column).dx,
                    top: topLeft(node.row, node.column).dy,
                    width: _node.width,
                    height: _node.height,
                    child: _nodeCard(
                      node,
                      node.variation != null &&
                          node.variation == node.layer.chosen &&
                          node.layer.chosenPly == _explorer.current,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _explorer,
    builder: (context, _) {
      final screen = MediaQuery.sizeOf(context);
      final current = _explorer.current;
      return Scaffold(
        appBar: AppBar(
          title: Text(
            _explorer.opening?.shortName ?? 'Posizione iniziale',
            style: const TextStyle(fontSize: 18),
          ),
        ),
        body: Column(
          children: [
            MiniChessboard(
              fen: fenFromKey(_explorer.key),
              size: min(screen.width, screen.height * 0.28),
              flipped: _flipped,
              squares: current == 0
                  ? const {}
                  : changedSquares(_explorer.keyAt(current - 1), _explorer.key),
            ),
            ExplorerNavigation(
              explorer: _explorer,
              onFlip: () => setState(() => _flipped = !_flipped),
            ),
            const Divider(height: 1),
            Expanded(
              child: _explorer.isReady
                  ? _graph()
                  : const Center(child: CircularProgressIndicator()),
            ),
          ],
        ),
      );
    },
  );
}

class _EdgePainter extends CustomPainter {
  final List<({Offset from, Offset to, bool chosen})> edges;
  final ColorScheme colors;

  _EdgePainter(this.edges, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    for (final (:from, :to, :chosen) in edges) {
      final middle = (from.dy + to.dy) / 2;
      canvas.drawPath(
        Path()
          ..moveTo(from.dx, from.dy)
          ..cubicTo(from.dx, middle, to.dx, middle, to.dx, to.dy),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = chosen ? 4 : 1.5
          ..color = chosen ? colors.primary : colors.outline,
      );
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) => true;
}
