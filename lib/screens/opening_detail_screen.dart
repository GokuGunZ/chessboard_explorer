import 'dart:math';

import 'package:chessboard_explorer/helper/opening_explorer.dart';
import 'package:chessboard_explorer/helper/opening_theory.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/helper/saved_openings.dart';
import 'package:chessboard_explorer/helper/studied_games.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:chessboard_explorer/models/opening_sheet.dart';
import 'package:chessboard_explorer/screens/opening_graph_screen.dart';
import 'package:chessboard_explorer/widgets/imported_game_tile.dart';
import 'package:chessboard_explorer/widgets/noted_games_view.dart';
import 'package:chessboard_explorer/widgets/opening_board.dart';
import 'package:chessboard_explorer/widgets/opening_sheet_view.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:chessboard_explorer/widgets/review_view.dart';
import 'package:chessboard_explorer/widgets/variation_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_chess_board/flutter_chess_board.dart';

/// Le aperture da esplorare: la scacchiera decide titolo, scheda di studio,
/// varianti e partite, in avanti e indietro.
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

class _OpeningDetailScreenState extends State<OpeningDetailScreen>
    with TickerProviderStateMixin {
  OpeningBook get _book => widget.book;
  StudiedGames? get _games => widget.games;
  Opening? get _opening => _explorer.opening;

  late final _explorer = OpeningExplorer(
    _book,
    widget.opening,
    games: widget.games,
  )..addListener(_onExplored);
  late final _board = ChessBoardController.fromFEN(fenFromKey(_explorer.key));

  late final List<String> _tabNames = [
    'Studio',
    'Varianti',
    'Partite note',
    if (widget.games != null) ...['Giocate', 'Da rivedere'],
  ];
  late final _tabs = TabController(
    length: _tabNames.length,
    initialIndex: _book.sheetOf(widget.opening) == null ? 1 : 0,
    vsync: this,
  )..addListener(_onTab);

  late bool _fromBlack = widget.opening.family.name.contains('Defense');
  bool _onlyPlayed = false;
  bool _failed = false;
  Set<String>? _saved;

  // La revisione rilegge tutte le partite: si aggiorna solo quando si guarda
  Opening? _reviewed;

  // La card scelta che diventa il titolo
  final _titleKey = GlobalKey();
  late final _flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  OverlayEntry? _flying;
  List<String> _flightPath = const []; // posizioni da far vedere nel mentre

  @override
  void initState() {
    super.initState();
    _flight.addListener(_onFlight);
    loadSavedOpenings().then((names) {
      if (mounted) setState(() => _saved = names);
    });
    _loadTheory();
  }

  Future<void> _loadTheory() async {
    try {
      final theory = await OpeningTheory.load(_book);
      if (mounted) _explorer.theory = theory;
    } catch (e) {
      debugPrint('Errore nelle varianti: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _flying?.remove();
    _flight.dispose();
    _tabs.dispose();
    _explorer.dispose();
    _board.dispose();
    super.dispose();
  }

  void _onTab() {
    if (_tabNames[_tabs.index] == 'Da rivedere' && _reviewed != _opening) {
      setState(() => _reviewed = _opening);
    }
  }

  void _onExplored() {
    if (_flying == null) _board.loadFen(fenFromKey(_explorer.key));
    _onTab();
    setState(() {});
  }

  void _onFlight() {
    // Le mosse della variante si vedono una alla volta
    final step = (_flight.value * _flightPath.length).floor();
    if (step < _flightPath.length) {
      final fen = fenFromKey(_flightPath[step]);
      if (positionKey(_board.getFen()) != _flightPath[step]) {
        _board.loadFen(fen);
      }
    }
  }

  void _endFlight() {
    if (_flying == null) return;
    _flying!.remove();
    _flying = null;
    _board.loadFen(fenFromKey(_explorer.key));
    setState(() {});
  }

  /// Gioca la variante: la card vola a prendere il posto del titolo.
  void _choose(Variation variation, BuildContext card) {
    if (_flying != null) return;
    Rect rectOf(BuildContext context) {
      final box = context.findRenderObject()! as RenderBox;
      return box.localToGlobal(Offset.zero) & box.size;
    }

    final from = rectOf(card);
    final to = rectOf(_titleKey.currentContext!);
    final colors = Theme.of(context).colorScheme;
    final name = variation.opening!.shortName;
    _flightPath = variation.keys;
    _flying = OverlayEntry(
      builder: (_) => AnimatedBuilder(
        animation: _flight,
        builder: (_, _) {
          final t = Curves.easeInOutCubic.transform(_flight.value);
          return Positioned.fromRect(
            rect: Rect.lerp(from, to, t)!,
            child: IgnorePointer(
              child: Material(
                color: colors.primaryContainer.withValues(alpha: 1 - t),
                borderRadius: BorderRadius.circular(12 * (1 - t)),
                clipBehavior: Clip.antiAlias,
                child: Align(
                  alignment: Alignment.lerp(
                    Alignment.topLeft,
                    Alignment.centerLeft,
                    t,
                  )!,
                  child: Padding(
                    padding: EdgeInsets.all(6 * (1 - t)),
                    child: Text(
                      name,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14 + 4 * t,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    Overlay.of(context).insert(_flying!);
    _explorer.follow(variation);
    _flight.forward(from: 0).then((_) {
      if (mounted) _endFlight();
    });
  }

  Future<void> _toggleSaved(Opening opening) async {
    final saved = !_saved!.contains(opening.name);
    setState(() {
      saved ? _saved!.add(opening.name) : _saved!.remove(opening.name);
    });
    await setOpeningSaved(opening.name, saved);
  }

  void _openGraph() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          OpeningGraphScreen(explorer: _explorer, flipped: _fromBlack),
    ),
  );

  /// Il titolo: quello nuovo scende al suo posto, quello vecchio se ne va.
  Widget _title() {
    final opening = _opening;
    final subtitle = opening == null
        ? null
        : opening.parent?.name ?? italianNames[opening.name];
    return ClipRect(
      key: _titleKey,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.centerLeft,
          children: [...previous, ?current],
        ),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, -1),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: SizedBox(
          key: ValueKey(opening?.name),
          width: double.infinity,
          // Finché la card è in volo il titolo nuovo è lei
          child: Opacity(
            opacity: _flying == null ? 1 : 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  opening?.shortName ?? 'Posizione iniziale',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 18),
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Mentre si guarda una linea della scheda dice quale, e come tornare.
  Widget _lesson() {
    final lesson = _explorer.lesson;
    if (lesson == null) return const SizedBox(height: 8);
    return Padding(
      padding: const EdgeInsets.only(left: 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Stai guardando: $lesson',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: _explorer.closeLesson,
            child: const Text('Chiudi'),
          ),
        ],
      ),
    );
  }

  Widget _studyTab() {
    final opening = _opening;
    if (opening == null) {
      return const Center(child: Text('Scegli una prima mossa in Varianti'));
    }
    final sheet = _book.sheetOf(opening);
    if (sheet != null) {
      return OpeningSheetView(
        key: ValueKey(opening.name),
        sheet: sheet,
        book: _book,
        games: _games,
        onOpen: _explorer.open,
        onShowLine: (SheetLine line) =>
            _explorer.study(line.title, line.moves, line.ply),
      );
    }
    Opening? parent = opening.parent;
    while (parent != null && _book.sheetOf(parent) == null) {
      parent = parent.parent;
    }
    final studied = parent;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Questa variante non ha ancora una scheda di studio.'),
          if (studied != null)
            TextButton(
              onPressed: () => _explorer.open(studied),
              child: Text('Vai alla scheda di ${studied.name}'),
            ),
        ],
      ),
    );
  }

  Widget _variationsTab() {
    if (_failed) {
      return const Center(child: Text('Impossibile leggere le varianti'));
    }
    if (!_explorer.isReady) {
      return const Center(child: CircularProgressIndicator());
    }
    bool played(Variation v) => (_games?.countIn(v.opening!) ?? 0) > 0;
    final all = _explorer.variationsAt(_explorer.current);
    final playedCount =
        all.where(played).length +
        _explorer.earlierVariations.where(played).length;
    final filtered = _onlyPlayed && playedCount > 0;
    final shown = filtered ? all.where(played).toList() : all;
    final earlier = _explorer.earlierVariations
        .where((v) => !filtered || played(v))
        .toList();
    final active = _explorer.activeVariation;
    if (all.isEmpty && earlier.isEmpty) {
      return const Center(child: Text('Nessun\'altra variante con un nome'));
    }
    return LayoutBuilder(
      builder: (_, constraints) {
        // Due colonne: margini di 12 e 8 in mezzo, 6 dentro la card
        final board = (constraints.maxWidth - 12 * 2 - 8) / 2 - 12 - 4;
        Widget card(Variation v) => Builder(
          builder: (context) => VariationCard(
            variation: v,
            boardSize: board,
            flipped: _fromBlack,
            highlighted: v.opening == active,
            results: _games?.resultsIn(v.opening!),
            onTap: () => _choose(v, context),
          ),
        );
        final rows = <List<Variation>?>[
          for (var i = 0; i < shown.length; i += 2)
            shown.skip(i).take(2).toList(),
          if (earlier.isNotEmpty) null, // il titolo
          for (var i = 0; i < earlier.length; i += 2)
            earlier.skip(i).take(2).toList(),
        ];
        return ListView.builder(
          // In un'altra posizione si riparte dall'alto
          key: PageStorageKey((_explorer.key, filtered)),
          padding: const EdgeInsets.all(12),
          itemCount: 1 + rows.length,
          itemBuilder: (_, i) {
            if (i == 0) {
              return playedCount == 0
                  ? const SizedBox.shrink()
                  : Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(
                            'Tutte (${all.length + _explorer.earlierVariations.length})',
                          ),
                          selected: !filtered,
                          onSelected: (_) =>
                              setState(() => _onlyPlayed = false),
                        ),
                        ChoiceChip(
                          label: Text('Giocate ($playedCount)'),
                          selected: filtered,
                          onSelected: (_) => setState(() => _onlyPlayed = true),
                        ),
                      ],
                    );
            }
            final row = rows[i - 1];
            if (row == null) {
              return Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  'Varianti che si decidono prima',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: card(row.first)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: row.length > 1
                        ? card(row.last)
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _gamesTab(StudiedGames studied, Opening opening) {
    final white = studied.gamesIn(opening, asWhite: true);
    final black = studied.gamesIn(opening, asWhite: false);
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
    ];
    return ListView.builder(
      itemCount: header.length + games.length,
      itemBuilder: (_, i) => i < header.length
          ? header[i]
          : ImportedGameTile(
              game: games[i - header.length],
              studied: studied,
              startKey: opening.main.key,
            ),
    );
  }

  Widget _tab(String name) {
    final opening = _opening;
    final games = _games;
    final reviewed = _reviewed;
    return switch (name) {
      'Studio' => _studyTab(),
      'Varianti' => _variationsTab(),
      'Partite note' => NotedGamesView(
        book: _book,
        opening: opening,
        position: _explorer.key,
      ),
      'Giocate' when opening != null => _gamesTab(games!, opening),
      'Da rivedere' when reviewed != null => ReviewView(
        key: ValueKey(reviewed.name),
        studied: games!,
        opening: reviewed,
        colors: const [true, false],
        onOpen: (moves) => _explorer.study(
          numberedFrom(moves.length - 1, [moves.last]).single,
          moves,
          moves.length,
        ),
      ),
      _ => const Center(child: Text('Scegli prima un\'apertura')),
    };
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final opening = _opening;
    final saved = _saved?.contains(opening?.name) ?? false;
    return PopScope(
      canPop: !_explorer.canGoBack,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _explorer.goBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: _title(),
          actions: [
            IconButton(
              tooltip: 'Grafo',
              icon: const Icon(Icons.account_tree_outlined),
              onPressed: _openGraph,
            ),
            IconButton(
              tooltip: saved ? 'Togli dalle salvate' : 'Salva',
              icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
              onPressed: _saved == null || opening == null
                  ? null
                  : () => _toggleSaved(opening),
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
              onMove: () => _explorer.playTo(positionKey(_board.getFen())),
            ),
            ExplorerNavigation(
              explorer: _explorer,
              onFlip: () => setState(() => _fromBlack = !_fromBlack),
            ),
            _lesson(),
            TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.center,
              labelPadding: const EdgeInsets.symmetric(horizontal: 9),
              tabs: [for (final name in _tabNames) Tab(text: name)],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [for (final name in _tabNames) _tab(name)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
