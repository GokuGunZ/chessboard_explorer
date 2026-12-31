import 'dart:math';

import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/helper/saved_openings.dart';
import 'package:chessboard_explorer/helper/studied_games.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:chessboard_explorer/models/opening_sheet.dart';
import 'package:chessboard_explorer/widgets/imported_game_tile.dart';
import 'package:chessboard_explorer/widgets/opening_sheet_view.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:chessboard_explorer/widgets/review_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_chess_board/flutter_chess_board.dart';

/// Un'apertura o una variante: scacchiera da esplorare, scheda di studio,
/// varianti e partite giocate.
class OpeningDetailScreen extends StatefulWidget {
  final OpeningBook book;
  final Opening opening;
  final StudiedGames? games;

  const OpeningDetailScreen({
    super.key,
    required this.book,
    required this.opening,
    this.games,
  });

  @override
  State<OpeningDetailScreen> createState() => _OpeningDetailScreenState();
}

class _OpeningDetailScreenState extends State<OpeningDetailScreen> {
  Opening get _opening => widget.opening;
  OpeningBook get _book => widget.book;
  StudiedGames? get _games => widget.games;

  late final _sheet = _book.sheetOf(_opening);
  late final _baseMoves = _book.movesOf(_opening);
  late final _variations = _sortedVariations();
  late final _otherFamilies = _book.familiesFrom(_opening);

  // La linea sulla scacchiera: _keys ha un elemento in più di _moves
  late List<String> _moves = _baseMoves;
  late List<String> _keys = positionsOf(_moves);
  late int _current = _moves.length;
  late final _board = ChessBoardController.fromFEN(fenFromKey(_keys.last));

  late bool _fromBlack = _opening.family.name.contains('Defense');
  bool _onlyPlayed = false;
  bool? _saved;

  @override
  void initState() {
    super.initState();
    loadSavedOpenings().then((names) {
      if (mounted) setState(() => _saved = names.contains(_opening.name));
    });
  }

  @override
  void dispose() {
    _board.dispose();
    super.dispose();
  }

  /// Prima le varianti giocate, poi quelle che si decidono prima.
  List<Opening> _sortedVariations() {
    int played(Opening o) => _games?.countIn(o) ?? 0;
    return [..._opening.children]..sort((a, b) {
      final byPlayed = played(b).compareTo(played(a));
      if (byPlayed != 0) return byPlayed;
      final byLength = a.moves.length.compareTo(b.moves.length);
      return byLength != 0 ? byLength : a.name.compareTo(b.name);
    });
  }

  Future<void> _toggleSaved() async {
    final saved = !_saved!;
    setState(() => _saved = saved);
    await setOpeningSaved(_opening.name, saved);
  }

  void _open(Opening opening) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          OpeningDetailScreen(book: _book, opening: opening, games: _games),
    ),
  );

  void _goTo(int index) {
    setState(() => _current = index);
    _board.loadFen(fenFromKey(_keys[index]));
  }

  void _showLine(List<String> moves, int ply) {
    _moves = moves;
    _keys = positionsOf(moves);
    _goTo(ply);
  }

  /// Mossa fatta trascinando un pezzo: continua la linea o ne inizia un'altra.
  void _onBoardMove() {
    final key = positionKey(_board.getFen());
    if (_current < _moves.length && _keys[_current + 1] == key) {
      return _goTo(_current + 1);
    }
    final san = sanBetween(_keys[_current], key);
    if (san == null) return;
    _moves = [..._moves.take(_current), san];
    _keys = [..._keys.take(_current + 1), key];
    _goTo(_moves.length);
  }

  Widget _navigation() {
    final played = numberedMoves(_moves.take(_current).toList());
    final whole = numberedMoves(_moves);
    return Row(
      children: [
        IconButton(
          tooltip: 'Posizione iniziale',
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
          onPressed: _current == _moves.length
              ? null
              : () => _goTo(_current + 1),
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
          onPressed: () => setState(() => _fromBlack = !_fromBlack),
        ),
      ],
    );
  }

  /// Il nome della posizione sulla scacchiera, se non è quella della pagina.
  Widget _recognized() {
    final found = _book.recognize(_keys.sublist(0, _current + 1));
    final elsewhere = found != null && found != _opening;
    return SizedBox(
      height: 40,
      child: Align(
        child: elsewhere
            ? TextButton(
                onPressed: () => _open(found),
                child: Text(
                  'Sei in: ${found.name}',
                  overflow: TextOverflow.ellipsis,
                ),
              )
            : Text(
                found == null
                    ? 'Muovi i pezzi per riconoscere un\'apertura'
                    : 'Muovi i pezzi per esplorare',
                style: const TextStyle(fontSize: 12),
              ),
      ),
    );
  }

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _openingTile(Opening opening, {required bool isVariation}) {
    final results = _games?.resultsIn(opening);
    final moves = _book.movesOf(opening);
    return ListTile(
      title: Text(isVariation ? opening.shortName : opening.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(movesAfter(moves, _baseMoves)),
          if (results != null && results.total > 0) ...[
            const SizedBox(height: 4),
            Text(scoreLabel(results)),
            const SizedBox(height: 4),
            ResultBar(results: results),
          ],
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(opening),
    );
  }

  Widget _variationsTab() {
    bool played(Opening o) => (_games?.countIn(o) ?? 0) > 0;
    final playedCount = _variations.where(played).length;
    final variations = _onlyPlayed
        ? _variations.where(played).toList()
        : _variations;
    final families = _onlyPlayed
        ? _otherFamilies.where(played).toList()
        : _otherFamilies;
    if (_variations.isEmpty && _otherFamilies.isEmpty) {
      return const Center(child: Text('Nessun\'altra variante con un nome'));
    }
    final header = [
      if (playedCount > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text('Tutte (${_variations.length})'),
                selected: !_onlyPlayed,
                onSelected: (_) => setState(() => _onlyPlayed = false),
              ),
              ChoiceChip(
                label: Text('Giocate ($playedCount)'),
                selected: _onlyPlayed,
                onSelected: (_) => setState(() => _onlyPlayed = true),
              ),
            ],
          ),
        ),
    ];
    return ListView(
      children: [
        ...header,
        for (final o in variations) _openingTile(o, isVariation: true),
        if (families.isNotEmpty) _title('Altre aperture che nascono da qui'),
        for (final o in families) _openingTile(o, isVariation: false),
      ],
    );
  }

  Widget _gamesTab(StudiedGames studied) {
    final white = studied.gamesIn(_opening, asWhite: true);
    final black = studied.gamesIn(_opening, asWhite: false);
    final games = [...white, ...black]
      ..sort((a, b) => b.playedAt.compareTo(a.playedAt));
    if (games.isEmpty) {
      return Center(
        child: Text('Nessuna partita di ${studied.username} in questa linea'),
      );
    }
    final header = [
      for (final (label, list) in [('Bianco', white), ('Nero', black)])
        if (list.isNotEmpty)
          ListTile(
            title: Text(
              '${studied.username} col $label: '
              '${scoreLabel(ResultCount.of(list))}',
            ),
            subtitle: ResultBar(results: ResultCount.of(list)),
          ),
      _title('Partite'),
    ];
    return ListView.builder(
      itemCount: header.length + games.length,
      itemBuilder: (_, i) => i < header.length
          ? header[i]
          : ImportedGameTile(
              game: games[i - header.length],
              studied: studied,
              startKey: _opening.main.key,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final sheet = _sheet;
    final games = _games;
    final saved = _saved;
    final parent = _opening.parent;
    final italian = italianNames[_opening.name];
    final tabs = [
      if (sheet != null)
        (
          'Studio',
          OpeningSheetView(
            sheet: sheet,
            book: _book,
            games: games,
            onOpen: _open,
            onShowLine: (SheetLine line) => _showLine(line.moves, line.ply),
          ),
        ),
      ('Varianti', _variationsTab()),
      if (games != null) ...[
        ('Partite', _gamesTab(games)),
        (
          'Da rivedere',
          ReviewView(
            studied: games,
            opening: _opening,
            colors: const [true, false],
            onOpen: (moves) => _showLine(moves, moves.length),
          ),
        ),
      ],
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_opening.shortName, style: const TextStyle(fontSize: 18)),
              if (parent != null || italian != null)
                Text(
                  parent?.name ?? italian!,
                  style: const TextStyle(fontSize: 12),
                ),
            ],
          ),
          actions: [
            if (parent != null)
              IconButton(
                tooltip: 'Vai a ${parent.name}',
                icon: const Icon(Icons.account_tree_outlined),
                onPressed: () => _open(parent),
              ),
            IconButton(
              tooltip: saved == true ? 'Togli dalle salvate' : 'Salva',
              icon: Icon(
                saved == true ? Icons.bookmark : Icons.bookmark_border,
              ),
              onPressed: saved == null ? null : _toggleSaved,
            ),
          ],
        ),
        body: Column(
          children: [
            ChessBoard(
              controller: _board,
              size: min(screen.width, screen.height * 0.36),
              boardOrientation: _fromBlack
                  ? PlayerColor.black
                  : PlayerColor.white,
              onMove: _onBoardMove,
            ),
            _navigation(),
            _recognized(),
            TabBar(
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              tabs: [for (final (label, _) in tabs) Tab(text: label)],
            ),
            Expanded(
              child: TabBarView(children: [for (final (_, view) in tabs) view]),
            ),
          ],
        ),
      ),
    );
  }
}
