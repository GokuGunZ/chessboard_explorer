import 'package:chessboard_explorer/helper/opening_study.dart';
import 'package:flutter/material.dart';

/// Scelta dell'ordine con cui elencare le aperture.
class OpeningSortChips extends StatelessWidget {
  final OpeningSort selected;
  final void Function(OpeningSort) onSelected;

  const OpeningSortChips({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) => Padding(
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
            selected: selected == sort,
            onSelected: (_) => onSelected(sort),
          ),
      ],
    ),
  );
}
