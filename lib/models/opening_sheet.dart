import 'dart:convert';

/// Una linea da rivedere sulla scacchiera: un errore tipico o una partita.
class SheetLine {
  final String title;
  final String text;
  final List<String> moves;
  final int ply; // la semimossa di cui parla il testo

  SheetLine.fromJson(Map<String, dynamic> json)
    : title = json['title'],
      text = json['text'],
      moves = (json['moves'] as String).split(' '),
      ply = json['ply'];
}

/// La scheda di studio di un'apertura o di una variante: come si riconosce,
/// struttura dei pedoni, piani, varianti ed errori tipici.
class OpeningSheet {
  final String opening;
  final List<String> moves;
  final int evaluation; // centesimi di pedone, dal lato del Bianco
  final String summary;
  final String structure;
  final List<String> white;
  final List<String> black;
  final List<({String opening, String idea})> branches;
  final List<SheetLine> mistakes;
  final List<SheetLine> games;
  final String _source;

  OpeningSheet.fromJson(Map<String, dynamic> json)
    : opening = json['opening'],
      moves = (json['moves'] as String).split(' '),
      evaluation = json['evaluation'],
      summary = json['summary'],
      structure = json['structure'],
      white = List<String>.from(json['white']),
      black = List<String>.from(json['black']),
      branches = [
        for (final b in json['branches'])
          (opening: b['opening'] as String, idea: b['idea'] as String),
      ],
      mistakes = _lines(json['mistakes']),
      games = _lines(json['games']),
      _source = json['source'];

  static List<SheetLine> _lines(List? json) => [
    for (final line in json ?? const []) SheetLine.fromJson(line),
  ];

  String get sourceUrl =>
      'https://en.wikibooks.org/wiki/Chess_Opening_Theory/$_source';

  String get evaluationLabel {
    final pawns = (evaluation.abs() / 100)
        .toStringAsFixed(1)
        .replaceAll('.', ',');
    return switch (evaluation) {
      > 80 => 'meglio il Bianco (+$pawns)',
      < -80 => 'meglio il Nero (-$pawns)',
      >= 35 => 'un po\' meglio il Bianco (+$pawns)',
      <= -35 => 'un po\' meglio il Nero (-$pawns)',
      >= 10 => 'quasi pari, appena meglio il Bianco (+$pawns)',
      <= -10 => 'quasi pari, appena meglio il Nero (-$pawns)',
      _ => 'pari',
    };
  }
}

Map<String, OpeningSheet> parseSheets(String json) => {
  for (final sheet in jsonDecode(json)['sheets'])
    sheet['opening'] as String: OpeningSheet.fromJson(sheet),
};
