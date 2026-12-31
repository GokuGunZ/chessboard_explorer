import 'package:chessboard_explorer/helper/studied_games.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:chessboard_explorer/models/opening_sheet.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// La scheda di studio, sempre nello stesso ordine per ogni apertura.
class OpeningSheetView extends StatelessWidget {
  final OpeningSheet sheet;
  final OpeningBook book;
  final StudiedGames? games;
  final void Function(Opening) onOpen;
  final void Function(SheetLine) onShowLine;

  const OpeningSheetView({
    super.key,
    required this.sheet,
    required this.book,
    required this.games,
    required this.onOpen,
    required this.onShowLine,
  });

  Future<void> _copySource(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: sheet.sourceUrl));
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Link copiato')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;

    Widget title(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(text, style: theme.titleMedium),
    );
    Widget body(String text) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(text),
    );
    Widget points(List<String> items) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(child: Text(item)),
                ],
              ),
            ),
        ],
      ),
    );
    Widget branch(({String opening, String idea}) item) {
      final opening = book.byName(item.opening)!;
      final results = games?.resultsIn(opening);
      return ListTile(
        title: Text(
          '${movesAfter(book.movesOf(opening), sheet.moves)}  '
          '${opening.shortName}',
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(item.idea),
            if (results != null) ...[
              const SizedBox(height: 4),
              if (results.total == 0)
                const Text('Mai giocata', style: TextStyle(fontSize: 12))
              else ...[
                Text(scoreLabel(results)),
                const SizedBox(height: 4),
                ResultBar(results: results),
              ],
            ],
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => onOpen(opening),
      );
    }

    Widget line(SheetLine item) => ListTile(
      leading: const Icon(Icons.play_circle_outline),
      title: Text(item.title),
      subtitle: Text(item.text),
      onTap: () => onShowLine(item),
    );

    return ListView(
      children: [
        title('In breve'),
        body(sheet.summary),
        const SizedBox(height: 8),
        body('Secondo il computer: ${sheet.evaluationLabel}.'),
        title('Struttura dei pedoni'),
        body(sheet.structure),
        title('Cosa vuole il Bianco'),
        points(sheet.white),
        title('Cosa vuole il Nero'),
        points(sheet.black),
        if (sheet.branches.isNotEmpty) ...[
          title('Dove si dividono le strade'),
          for (final item in sheet.branches) branch(item),
        ],
        if (sheet.mistakes.isNotEmpty) ...[
          title('Errori tipici'),
          for (final item in sheet.mistakes) line(item),
        ],
        if (sheet.games.isNotEmpty) ...[
          title('Da rivedere sulla scacchiera'),
          for (final item in sheet.games) line(item),
        ],
        const Divider(height: 32),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Lettere inglesi: K re, Q donna, R torre, B alfiere, N cavallo.\n'
            'Testo tradotto e rielaborato da Wikibooks, Chess Opening Theory, '
            'licenza CC BY-SA 4.0. Valutazioni Stockfish dal database di '
            'Lichess.',
            style: theme.bodySmall,
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.link),
            label: const Text('Copia il link alla fonte'),
            onPressed: () => _copySource(context),
          ),
        ),
      ],
    );
  }
}
