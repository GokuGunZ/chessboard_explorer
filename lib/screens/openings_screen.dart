import 'package:chessboard_explorer/helper/game_collection_storage.dart';
import 'package:chessboard_explorer/helper/opening_study.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/helper/saved_openings.dart';
import 'package:chessboard_explorer/helper/studied_games.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:chessboard_explorer/screens/opening_detail_screen.dart';
import 'package:chessboard_explorer/widgets/opening_sort_chips.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/material.dart';

/// La sezione Aperture: giocate, salvate, famose e ricerca nell'elenco.
class OpeningsScreen extends StatefulWidget {
  const OpeningsScreen({super.key});

  @override
  State<OpeningsScreen> createState() => _OpeningsScreenState();
}

class _OpeningsScreenState extends State<OpeningsScreen> {
  final _search = TextEditingController();
  OpeningBook? _book;
  bool _failed = false;
  Set<String> _saved = const {};

  // Raccolte importate per giocatore: la stessa partita conta una volta sola
  Map<String, List<GameCollection>> _players = const {};
  String? _player;
  StudiedGames? _games;
  bool _gamesFailed = false;

  bool _asWhite = true;
  var _sort = OpeningSort.mostPlayed;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final book = await OpeningBook.load();
      final saved = await loadSavedOpenings();
      final players = <String, List<GameCollection>>{};
      for (final c in await loadGameCollections()) {
        if (c.total > 0) {
          players.putIfAbsent(c.username.toLowerCase(), () => []).add(c);
        }
      }
      final last = await loadOpeningsPlayer();
      if (!mounted) return;
      setState(() {
        _book = book;
        _saved = saved;
        _players = players;
      });
      if (players.isNotEmpty) {
        await _selectPlayer(
          players.containsKey(last) ? last! : players.keys.first,
        );
      }
    } catch (e) {
      debugPrint('Errore nelle aperture: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _selectPlayer(String player) async {
    setState(() {
      _player = player;
      _games = null;
      _gamesFailed = false;
    });
    try {
      final games = await StudiedGames.load(_players[player]!);
      // Nel frattempo può essere stato scelto un altro giocatore
      if (!mounted || _player != player) return;
      setState(() {
        _games = games;
        if (games.index(asWhite: _asWhite).games.isEmpty) _asWhite = !_asWhite;
      });
    } catch (e) {
      debugPrint('Errore nelle partite di $player: $e');
      if (mounted && _player == player) setState(() => _gamesFailed = true);
    }
  }

  Future<void> _open(Opening opening) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            OpeningDetailScreen(book: _book!, opening: opening, games: _games),
      ),
    );
    final saved = await loadSavedOpenings();
    if (mounted) setState(() => _saved = saved);
  }

  Widget _tile(Opening opening, {ResultCount? results}) {
    final shown = results ?? _games?.resultsIn(opening);
    final italian = italianNames[opening.name];
    return ListTile(
      title: Text(opening.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (italian != null) Text(italian),
          Text(numberedMoves(_book!.movesOf(opening))),
          if (shown != null && shown.total > 0) ...[
            const SizedBox(height: 4),
            Text(scoreLabel(shown)),
            const SizedBox(height: 4),
            ResultBar(results: shown),
          ],
        ],
      ),
      trailing: _book!.sheetOf(opening) == null
          ? const Icon(Icons.chevron_right)
          : const Tooltip(
              message: 'Con scheda di studio',
              child: Icon(Icons.menu_book),
            ),
      onTap: () => _open(opening),
    );
  }

  Widget _message(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );

  Widget _playedTab() {
    if (_players.isEmpty) {
      return _message(
        'Importa le tue partite da "Partite importate" per vedere qui le '
        'aperture che giochi.',
      );
    }
    final games = _games;
    final index = games?.index(asWhite: _asWhite);
    final average = index == null ? 0.0 : ResultCount.of(index.games).score;
    ResultCount results(Opening o) =>
        ResultCount.of(games!.gamesIn(o, asWhite: _asWhite));
    final played = games == null
        ? const <Opening>[]
        : sortOpenings(
            _book!.families
                .where((o) => games.gamesIn(o, asWhite: _asWhite).isNotEmpty)
                .toList(),
            results,
            _sort,
            average,
          );
    return Column(
      children: [
        const SizedBox(height: 8),
        if (_players.length > 1)
          DropdownButton<String>(
            value: _player,
            items: [
              for (final MapEntry(:key, :value) in _players.entries)
                DropdownMenuItem(
                  value: key,
                  child: Text('Partite di ${value.first.username}'),
                ),
            ],
            onChanged: (player) {
              if (player == null) return;
              saveOpeningsPlayer(player);
              _selectPlayer(player);
            },
          )
        else
          Text('Partite di ${_players.values.first.first.username}'),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('Col Bianco')),
            ButtonSegment(value: false, label: Text('Col Nero')),
          ],
          selected: {_asWhite},
          onSelectionChanged: (s) => setState(() => _asWhite = s.first),
        ),
        OpeningSortChips(
          selected: _sort,
          onSelected: (sort) => setState(() => _sort = sort),
        ),
        Expanded(
          child: games == null
              ? _gamesFailed
                    ? _message('Impossibile leggere le partite')
                    : const Center(child: CircularProgressIndicator())
              : played.isEmpty
              ? _message('Nessuna partita con questo colore')
              : ListView.builder(
                  itemCount: played.length,
                  itemBuilder: (_, i) =>
                      _tile(played[i], results: results(played[i])),
                ),
        ),
      ],
    );
  }

  Widget _savedTab() {
    final saved = _saved.map(_book!.byName).whereType<Opening>().toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    if (saved.isEmpty) {
      return _message(
        'Apri un\'apertura e tocca il segnalibro in alto per ritrovarla qui.',
      );
    }
    return ListView(children: saved.map(_tile).toList());
  }

  Widget _famousTab() => ListView(
    children: [
      for (final group in famousOpenings) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            group.title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        for (final name in group.names) _tile(_book!.byName(name)!),
      ],
    ],
  );

  Widget _results() {
    final found = _book!.search(_search.text);
    return found.isEmpty
        ? _message('Nessuna apertura con questo nome')
        : ListView.builder(
            itemCount: found.length,
            itemBuilder: (_, i) => _tile(found[i]),
          );
  }

  @override
  Widget build(BuildContext context) {
    final searching = _search.text.trim().isNotEmpty;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Aperture'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Giocate'),
              Tab(text: 'Salvate'),
              Tab(text: 'Famose'),
            ],
          ),
        ),
        body: _book == null
            ? _failed
                  ? _message('Impossibile caricare le aperture')
                  : const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: TextField(
                      controller: _search,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: 'Cerca un\'apertura o una variante',
                        border: const OutlineInputBorder(),
                        isDense: true,
                        suffixIcon: searching
                            ? IconButton(
                                tooltip: 'Cancella la ricerca',
                                icon: const Icon(Icons.clear),
                                onPressed: () => setState(_search.clear),
                              )
                            : null,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  Expanded(
                    child: searching
                        ? _results()
                        : TabBarView(
                            children: [_playedTab(), _savedTab(), _famousTab()],
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}
