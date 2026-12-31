// Rigenera assets/openings/openings.tsv dall'elenco di Lichess (CC0):
//   dart run scripts/build_openings.dart
// Ogni riga: codice ECO, nome, mosse, posizione raggiunta (vedi positionKey).
import 'dart:convert';
import 'dart:io';

import 'package:chessboard_explorer/helper/position_helper.dart';

/// Versione dell'elenco: github.com/lichess-org/chess-openings
const _commit = '468fab651fdf9d85683f1536b60a90c069b45c32';

Future<void> main() async {
  final client = HttpClient();
  final rows = <String>[];
  for (final volume in ['a', 'b', 'c', 'd', 'e']) {
    final request = await client.getUrl(
      Uri.parse(
        'https://raw.githubusercontent.com/lichess-org/chess-openings/'
        '$_commit/$volume.tsv',
      ),
    );
    final response = await request.close();
    if (response.statusCode != 200) {
      throw HttpException('$volume.tsv: ${response.statusCode}');
    }
    final text = await utf8.decodeStream(response);
    for (final line in text.trim().split('\n').skip(1)) {
      final [eco, name, pgn] = line.trim().split('\t');
      final moves = movesFromPgn(pgn);
      rows.add(
        [eco, name, moves.join(' '), positionsOf(moves).last].join('\t'),
      );
    }
  }
  client.close();
  File(
    'assets/openings/openings.tsv',
  ).writeAsStringSync('${rows.join('\n')}\n');
  stdout.writeln('${rows.length} posizioni');
}
