import 'dart:math';

import 'package:chessboard_explorer/helper/game_collection_storage.dart';
import 'package:chessboard_explorer/helper/opening_study.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:chessboard_explorer/screens/imported_game_screen.dart';
import 'package:chessboard_explorer/widgets/line_graph_view.dart';
import 'package:chessboard_explorer/widgets/openings_view.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_chess_board/flutter_chess_board.dart';

typedef _Indexes = ({PositionIndex white, PositionIndex black});

/// Oltre questo numero di partite si studiano solo le prime 20 mosse.
const _manyGames = 500;
const _openingPlies = 40;

_Indexes _buildIndexes(List<String> months) {
  final games = decodeGames(months);
  final maxPlies = games.length > _manyGames ? _openingPlies : null;
  return (
    white: PositionIndex(games.where((g) => g.userIsWhite), maxPlies: maxPlies),
    black: PositionIndex(
      games.where((g) => !g.userIsWhite),
      maxPlies: maxPlies,
    ),
  );
}

/// Studio di una raccolta: posizione per posizione, per aperture e nel grafo.
class CollectionAnalysisScreen extends StatefulWidget {
  final GameCollection collection;

  const CollectionAnalysisScreen({super.key, required this.collection});

  @override
  State<CollectionAnalysisScreen> createState() =>
      _CollectionAnalysisScreenState();
}

class _CollectionAnalysisScreenState extends State<CollectionAnalysisScreen>
    with SingleTickerProviderStateMixin {
  final _board = ChessBoardController();
  late final _tabs = TabController(length: 3, vsync: this);
  _Indexes? _indexes;
  bool _failed = false;
  bool _asWhite = true;

  // Percorso dalla posizione iniziale: _keys ha un elemento in più di _moves
  final _keys = [initialPositionKey];
  final _moves = <String>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final months = await loadRawGames(widget.collection);
      final indexes = await compute(_buildIndexes, months);
      if (!mounted) return;
      setState(() {
        _indexes = indexes;
        _asWhite = indexes.white.games.isNotEmpty;
      });
    } catch (e) {
      debugPrint('Errore nelle statistiche: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _board.dispose();
    super.dispose();
  }

  void _show() => _board.loadFen(fenFromKey(_keys.last));

  void _play(Iterable<LineStep> steps) {
    setState(() {
      for (final step in steps) {
        _moves.add(step.san);
        _keys.add(step.key);
      }
    });
    _show();
  }

  /// Mossa fatta trascinando un pezzo.
  void _onBoardMove() {
    final key = positionKey(_board.getFen());
    final san = sanBetween(_keys.last, key);
    if (san != null) _play([(san: san, key: key)]);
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

  void _openLine(List<LineStep> path) {
    _backTo(0);
    _play(path);
    _tabs.animateTo(0);
  }

  Widget _moveTile(PlayedMove move) => ListTile(
    title: Row(
      children: [
        Text(move.san, style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            scoreLabel(move.results),
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ],
    ),
    subtitle: ResultBar(results: move.results),
    onTap: () => _play([(san: move.san, key: move.nextKey)]),
  );

  Widget _ordersTile(List<MoveOrder> orders) => ExpansionTile(
    title: Text('Ci si arriva in ${orders.length} modi diversi'),
    children: [
      for (final order in orders)
        ListTile(
          dense: true,
          title: Text(numberedMoves(order.moves)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(scoreLabel(order.results)),
              const SizedBox(height: 4),
              ResultBar(results: order.results),
            ],
          ),
        ),
    ],
  );

  Widget _gameTile(ImportedGame game) {
    final opponent = game.opponent.isEmpty
        ? widget.collection.opponent
        : game.opponent;
    return ListTile(
      dense: true,
      leading: Icon(Icons.circle, size: 14, color: resultColor(game.result)),
      minLeadingWidth: 14,
      title: Text(
        '${resultLabel(game.result)}'
        '${widget.collection.isSinglePlayer ? ' contro $opponent' : ''}, '
        '${formatDate(game.playedAt)}'
        '${game.timeClass.isEmpty ? '' : ', ${game.timeClass}'}',
      ),
      subtitle: game.opening.isEmpty ? null : Text(game.opening),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ImportedGameScreen(
            game: game,
            username: widget.collection.username,
            opponent: opponent,
            startKey: _keys.last,
          ),
        ),
      ),
    );
  }

  String _movesHeading(PositionIndex index, bool noMoves) {
    if (noMoves) {
      return index.maxPlies == null
          ? 'Le partite finiscono qui'
          : 'Con più di $_manyGames partite si studiano le prime '
                '${_openingPlies ~/ 2} mosse: apri una partita per continuare';
    }
    final c = widget.collection;
    final playerToMove = _keys.last.split(' ')[1] == (_asWhite ? 'w' : 'b');
    if (playerToMove) {
      return c.isSinglePlayer ? 'Le mosse di ${c.username}' : 'Le tue mosse';
    }
    return c.isSinglePlayer
        ? 'Le mosse degli avversari'
        : 'Le mosse di ${c.opponent}';
  }

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _positionDetails(PositionIndex index) {
    final moves = index.movesAt(_keys.last);
    final games = index.gamesAt(_keys.last);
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
    final orders = index.ordersTo(_keys.last);
    final opening = _moves.isEmpty ? '' : commonOpening(games);
    final header = [
      if (opening.isNotEmpty) _title(openingFamily(opening)),
      if (orders.length > 1) _ordersTile(orders),
      _title(_movesHeading(index, moves.isEmpty)),
      ...moves.map(_moveTile),
      _title('Partite in questa posizione: ${games.length}'),
    ];
    // Le partite possono essere centinaia: si costruiscono solo le visibili
    return ListView.builder(
      key: ValueKey(_keys.last), // ogni posizione riparte dall'alto
      itemCount: header.length + games.length,
      itemBuilder: (_, i) =>
          i < header.length ? header[i] : _gameTile(games[i - header.length]),
    );
  }

  Widget _navigation() => Row(
    children: [
      IconButton(
        tooltip: 'Posizione iniziale',
        icon: const Icon(Icons.first_page),
        onPressed: _moves.isEmpty ? null : () => _backTo(0),
      ),
      IconButton(
        tooltip: 'Mossa precedente',
        icon: const Icon(Icons.chevron_left),
        onPressed: _moves.isEmpty ? null : () => _backTo(_moves.length - 1),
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
  );

  Widget _positionTab(PositionIndex index) {
    final screen = MediaQuery.sizeOf(context);
    return Column(
      children: [
        ChessBoard(
          controller: _board,
          size: min(screen.width, screen.height * 0.38),
          boardOrientation: _asWhite ? PlayerColor.white : PlayerColor.black,
          onMove: _onBoardMove,
        ),
        _navigation(),
        const Divider(height: 1),
        Expanded(child: _positionDetails(index)),
      ],
    );
  }

  Widget _graphTab(PositionIndex index) => Column(
    children: [
      _navigation(),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
          'Media col ${_asWhite ? 'Bianco' : 'Nero'} '
          '${(ResultCount.of(index.games).score * 100).round()}%: '
          'verde se va meglio, rosso se va peggio',
          style: const TextStyle(fontSize: 12),
        ),
      ),
      const Divider(height: 1),
      Expanded(
        child: index.gamesAt(_keys.last).isEmpty
            ? const Center(
                child: Text('Nessuna partita passa da questa posizione.'),
              )
            : LineGraphView(
                key: ValueKey((_asWhite, _keys.last)),
                index: index,
                start: _keys.last,
                flipped: !_asWhite,
                onOpen: _play,
              ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final c = widget.collection;
    final indexes = _indexes;
    final index = _asWhite ? indexes?.white : indexes?.black;
    return Scaffold(
      appBar: AppBar(
        title: Text(c.isSinglePlayer ? c.username : 'Contro ${c.opponent}'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Posizione'),
            Tab(text: 'Aperture'),
            Tab(text: 'Grafo'),
          ],
        ),
      ),
      body: index == null
          ? Center(
              child: _failed
                  ? const Text('Impossibile calcolare le statistiche')
                  : const CircularProgressIndicator(),
            )
          : Column(
              children: [
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: true,
                      label: Text(
                        c.isSinglePlayer ? 'Col Bianco' : 'Io col Bianco',
                      ),
                    ),
                    ButtonSegment(
                      value: false,
                      label: Text(
                        c.isSinglePlayer ? 'Col Nero' : 'Io col Nero',
                      ),
                    ),
                  ],
                  selected: {_asWhite},
                  onSelectionChanged: (s) => _setColor(s.first),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    // Lo scorrimento laterale serve alla scacchiera e al grafo
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _positionTab(index),
                      OpeningsView(
                        key: ValueKey(_asWhite),
                        index: index,
                        onOpen: _openLine,
                      ),
                      _graphTab(index),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
