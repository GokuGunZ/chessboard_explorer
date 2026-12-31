import 'package:chessboard_explorer/helper/opening_study.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/helper/studied_games.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:chessboard_explorer/widgets/opening_sort_chips.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/material.dart';

/// Aperture giocate, ognuna con i suoi filoni.
class OpeningsView extends StatefulWidget {
  final StudiedGames games;
  final bool asWhite;
  final void Function(List<LineStep> path) onOpen;
  final void Function(Opening) onStudy;

  const OpeningsView({
    super.key,
    required this.games,
    required this.asWhite,
    required this.onOpen,
    required this.onStudy,
  });

  @override
  State<OpeningsView> createState() => _OpeningsViewState();
}

class _OpeningsViewState extends State<OpeningsView>
    with AutomaticKeepAliveClientMixin {
  late final _index = widget.games.index(asWhite: widget.asWhite);
  late final _families = openingFamilies(
    _index,
    (game) => widget.games.openingOf(game)?.family.name ?? 'Senza nome',
  );
  late final _average = ResultCount.of(_index.games).score;
  var _sort = OpeningSort.mostPlayed;

  @override
  bool get wantKeepAlive => true;

  Widget _line(OpeningLine line) => ListTile(
    contentPadding: const EdgeInsets.fromLTRB(32, 0, 16, 8),
    title: Text(
      widget.games.book.recognize([
            for (final step in line.path) step.key,
          ])?.name ??
          'Senza nome',
      style: const TextStyle(fontSize: 14),
    ),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(numberedMoves([for (final step in line.path) step.san])),
        const SizedBox(height: 4),
        Text(scoreLabel(line.results)),
        const SizedBox(height: 4),
        ResultBar(results: line.results),
      ],
    ),
    onTap: () => widget.onOpen(line.path),
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_families.isEmpty) {
      return const Center(child: Text('Nessuna partita con questo colore'));
    }
    final families = sortOpenings(_families, (f) => f.results, _sort, _average);
    return ListView.builder(
      itemCount: families.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return OpeningSortChips(
            selected: _sort,
            onSelected: (sort) => setState(() => _sort = sort),
          );
        }
        final family = families[i - 1];
        final opening = widget.games.book.byName(family.name);
        return ExpansionTile(
          key: PageStorageKey(family.name),
          title: Text(family.name),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(scoreLabel(family.results)),
              const SizedBox(height: 4),
              ResultBar(results: family.results),
            ],
          ),
          children: [
            if (opening != null)
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(32, 0, 16, 0),
                leading: const Icon(Icons.menu_book),
                title: const Text('Studia l\'apertura e le varianti'),
                onTap: () => widget.onStudy(opening),
              ),
            // I filoni si calcolano solo quando si apre la famiglia
            Builder(
              builder: (_) => Column(
                children: sortOpenings(
                  family.lines,
                  (l) => l.results,
                  _sort,
                  _average,
                ).map(_line).toList(),
              ),
            ),
          ],
        );
      },
    );
  }
}
