import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:flutter/material.dart';

const _colors = {
  GameResult.win: Color(0xFF2E7D32),
  GameResult.draw: Color(0xFF757575),
  GameResult.loss: Color(0xFFC62828),
};

/// Vittorie, patte e sconfitte in proporzione, con i numeri sotto.
class ResultBar extends StatelessWidget {
  final ResultCount results;

  const ResultBar({super.key, required this.results});

  @override
  Widget build(BuildContext context) {
    final counts = {
      GameResult.win: results.wins,
      GameResult.draw: results.draws,
      GameResult.loss: results.losses,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 8,
            child: Row(
              children: [
                for (final MapEntry(:key, :value) in counts.entries)
                  if (value > 0)
                    Expanded(
                      flex: value,
                      child: ColoredBox(
                        color: _colors[key]!,
                        child: const SizedBox.expand(),
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Vinte ${results.wins}, patte ${results.draws}, '
          'perse ${results.losses}',
          style: const TextStyle(fontSize: 12),
        ),
      ],
    );
  }
}

String resultLabel(GameResult result) => switch (result) {
  GameResult.win => 'Vinta',
  GameResult.draw => 'Patta',
  GameResult.loss => 'Persa',
};

Color resultColor(GameResult result) => _colors[result]!;

/// Verde se va meglio della media del giocatore, rosso se va peggio. Con poche
/// partite resta vicino al grigio della media.
Color scoreColor(ResultCount results, double average) =>
    switch (results.weightedScore(average) - average) {
      > 0.03 => _colors[GameResult.win]!,
      < -0.03 => _colors[GameResult.loss]!,
      _ => _colors[GameResult.draw]!,
    };

String scoreLabel(ResultCount results) =>
    '${results.total} ${results.total == 1 ? 'partita' : 'partite'}, '
    'punti ${(results.score * 100).round()}%';

String formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/'
    '${d.month.toString().padLeft(2, '0')}/${d.year}';
