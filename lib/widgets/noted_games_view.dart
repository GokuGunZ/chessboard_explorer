import 'package:chessboard_explorer/helper/noted_games.dart';
import 'package:chessboard_explorer/models/noted_game.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:chessboard_explorer/screens/noted_game_screen.dart';
import 'package:flutter/material.dart';

/// Le partite note di un'apertura: quelle dell'app, quelle aggiunte e, a
/// richiesta, quelle dei maestri dalla posizione sulla scacchiera.
class NotedGamesView extends StatefulWidget {
  final OpeningBook book;
  final Opening? opening; // null alla posizione iniziale
  final String position;
  final MasterGames? masters;

  const NotedGamesView({
    super.key,
    required this.book,
    required this.opening,
    required this.position,
    this.masters,
  });

  @override
  State<NotedGamesView> createState() => _NotedGamesViewState();
}

class _NotedGamesViewState extends State<NotedGamesView>
    with AutomaticKeepAliveClientMixin {
  late final _masters = widget.masters ?? MasterGames();
  List<NotedGame>? _noted;
  Map<dynamic, NotedGame> _added = const {};
  bool _failed = false;

  List<MasterGame>? _found;
  String? _foundAt; // la posizione cercata
  bool _busy = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final noted = await loadNotedGames();
      final added = await loadAddedGames();
      if (!mounted) return;
      setState(() {
        _noted = noted;
        _added = added;
      });
    } catch (e) {
      debugPrint('Errore nelle partite note: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _reload() async {
    final added = await loadAddedGames();
    if (mounted) setState(() => _added = added);
  }

  Future<void> _open(NotedGame game, {bool canAdd = false}) async {
    // Se la partita ci arriva per un'altra strada, si parte dall'apertura
    final starts = [widget.position, ?widget.opening?.main.key];
    final reached = game.positions;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NotedGameScreen(
          game: game,
          book: widget.book,
          canAdd: canAdd,
          startKey: starts.firstWhere(
            reached.contains,
            orElse: () => reached.first,
          ),
        ),
      ),
    );
    await _reload();
  }

  Future<void> _ask(Future<void> Function() request) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await request();
    } on MasterGamesException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      debugPrint('Errore nelle partite dei maestri: $e');
      if (mounted) setState(() => _error = 'Ricerca non riuscita, riprova');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _search() => _ask(() async {
    final position = widget.position;
    final found = await _masters.at(position);
    if (!mounted) return;
    setState(() {
      _found = found;
      _foundAt = position;
    });
  });

  Future<void> _openMaster(MasterGame master) => _ask(() async {
    final game = await _masters.load(master);
    if (mounted) await _open(game, canAdd: true);
  });

  Future<void> _paste() async {
    final game = await showDialog<NotedGame>(
      context: context,
      builder: (_) => const _PasteDialog(),
    );
    if (game == null) return;
    final added = await addNotedGame(game);
    await _reload();
    if (!mounted) return;
    final opening = game.openingIn(widget.book)?.name ?? 'partite note';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(added ? 'Aggiunta in: $opening' : 'C\'era già')),
    );
  }

  Future<void> _remove(dynamic key, NotedGame game) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Togliere la partita?'),
        content: Text(game.players),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Togli'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await removeNotedGame(key);
    await _reload();
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _tile(NotedGame game, {dynamic key}) => ListTile(
    title: Text(game.players),
    subtitle: Text(
      [game.details, if (game.text.isNotEmpty) game.text].join('\n'),
    ),
    trailing: key == null
        ? const Icon(Icons.chevron_right)
        : IconButton(
            tooltip: 'Togli',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _remove(key, game),
          ),
    onTap: () => _open(game),
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final noted = _noted;
    if (noted == null) {
      return Center(
        child: _failed
            ? const Text('Impossibile leggere le partite note')
            : const CircularProgressIndicator(),
      );
    }
    final opening = widget.opening;
    bool here(NotedGame game) =>
        opening == null || game.belongsTo(opening, widget.book);
    final shown = noted.where(here).toList();
    final added = _added.entries.where((e) => here(e.value)).toList();
    final found = _found;
    final error = _error;
    return ListView(
      children: [
        if (shown.isEmpty && added.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Nessuna partita nota per questa variante. Cercane una dei '
              'maestri o aggiungine una tua.',
            ),
          ),
        if (added.isNotEmpty) _heading('Aggiunte da te'),
        for (final MapEntry(:key, :value) in added) _tile(value, key: key),
        if (shown.isNotEmpty) _heading('Partite note'),
        for (final game in shown) _tile(game),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.search),
                label: const Text('Cerca fra i maestri'),
                onPressed: _busy ? null : _search,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Aggiungi da PGN'),
                onPressed: _paste,
              ),
            ],
          ),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (found != null && _foundAt == widget.position) ...[
          _heading(
            found.isEmpty
                ? 'Nessuna partita dei maestri da questa posizione'
                : 'Partite dei maestri, dall\'archivio di Lichess',
          ),
          for (final game in found)
            ListTile(
              dense: true,
              title: Text('${game.white} - ${game.black}'),
              subtitle: Text(
                '${game.year}, ${game.result.replaceAll('1/2-1/2', 'patta')}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _busy ? null : () => _openMaster(game),
            ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}

class _PasteDialog extends StatefulWidget {
  const _PasteDialog();

  @override
  State<_PasteDialog> createState() => _PasteDialogState();
}

class _PasteDialogState extends State<_PasteDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _add() {
    try {
      Navigator.of(context).pop(NotedGame.fromPgn(_text.text));
    } on FormatException catch (e) {
      final where = e.source == null ? '' : ': ${e.source}';
      setState(() => _error = '${e.message}$where');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Aggiungi una partita'),
    content: TextField(
      controller: _text,
      minLines: 5,
      maxLines: 10,
      decoration: InputDecoration(
        hintText: 'Incolla il PGN: 1. e4 c6 2. d4 d5 ...',
        errorText: _error,
        errorMaxLines: 3,
        border: const OutlineInputBorder(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annulla'),
      ),
      FilledButton(onPressed: _add, child: const Text('Aggiungi')),
    ],
  );
}
