import 'package:chessboard_explorer/helper/opening_study.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/material.dart';

/// Aperture giocate, ognuna con i suoi filoni.
class OpeningsView extends StatefulWidget {
  final PositionIndex index;
  final void Function(List<LineStep> path) onOpen;

  const OpeningsView({super.key, required this.index, required this.onOpen});

  @override
  State<OpeningsView> createState() => _OpeningsViewState();
}

class _OpeningsViewState extends State<OpeningsView>
    with AutomaticKeepAliveClientMixin {
  late final _families = openingFamilies(widget.index);
  late final _average = ResultCount.of(widget.index.games).score;
  var _sort = OpeningSort.mostPlayed;

  @override
  bool get wantKeepAlive => true;

  Widget _line(OpeningLine line) => ListTile(
    contentPadding: const EdgeInsets.fromLTRB(32, 0, 16, 8),
    title: Text(
      line.name.isEmpty ? 'Senza nome' : line.name,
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
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Wrap(
              spacing: 8,
              children: [
                for (final (sort, label) in const [
                  (OpeningSort.mostPlayed, 'Più giocate'),
                  (OpeningSort.best, 'Vanno meglio'),
                  (OpeningSort.worst, 'Vanno peggio'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _sort == sort,
                    onSelected: (_) => setState(() => _sort = sort),
                  ),
              ],
            ),
          );
        }
        final family = families[i - 1];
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
