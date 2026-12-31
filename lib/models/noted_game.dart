import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/models/opening_book.dart';

/// Una partita celebre: dell'elenco dell'app o aggiunta dall'utente.
class NotedGame {
  final String white;
  final String black;
  final String event;
  final int? year;
  final String result; // "1-0", "0-1", "1/2-1/2" o "*"
  final List<String> moves;
  final String text;
  final String source;
  final String opening; // solo se le mosse non bastano a riconoscerla

  NotedGame({
    required this.white,
    required this.black,
    required this.result,
    required this.moves,
    this.event = '',
    this.year,
    this.text = '',
    this.source = '',
    this.opening = '',
  });

  factory NotedGame.fromJson(Map<String, dynamic> json) => NotedGame(
    white: json['white'],
    black: json['black'],
    event: json['event'] ?? '',
    year: json['year'],
    result: json['result'],
    moves: (json['moves'] as String).split(' '),
    text: json['text'] ?? '',
    source: json['source'] ?? '',
    opening: json['opening'] ?? '',
  );

  /// Legge un PGN. Lancia [FormatException] se le mosse non sono valide.
  factory NotedGame.fromPgn(String pgn, {String source = ''}) {
    final tags = {
      for (final m in RegExp(r'\[(\w+)\s+"([^"]*)"\]').allMatches(pgn))
        m[1]!: m[2]!,
    };
    String tag(String name) {
      final value = tags[name] ?? '';
      return RegExp(r'^[?.\s]*$').hasMatch(value) ? '' : value;
    }

    final moves = movesFromPgn(_withoutVariations(pgn));
    if (moves.isEmpty) throw const FormatException('Nessuna mossa');
    if (tags.containsKey('FEN')) {
      throw const FormatException('La partita non parte dall\'inizio');
    }
    positionsOf(moves);
    final ending = RegExp(r'(1-0|0-1|1/2-1/2)\s*$').firstMatch(pgn.trim());
    return NotedGame(
      white: tag('White').isEmpty ? 'Bianco' : tag('White'),
      black: tag('Black').isEmpty ? 'Nero' : tag('Black'),
      event: tag('Event'),
      year: int.tryParse(tag('Date').split('.').first),
      result: tag('Result').isEmpty ? (ending?.group(1) ?? '*') : tag('Result'),
      moves: moves,
      source: source,
    );
  }

  static String _withoutVariations(String pgn) {
    // I commenti possono contenere parentesi: vanno tolti prima
    var text = pgn.replaceAll(RegExp(r'\{[^}]*\}'), ' ');
    final variation = RegExp(r'\([^()]*\)');
    while (variation.hasMatch(text)) {
      text = text.replaceAll(variation, ' ');
    }
    return text;
  }

  Map<String, dynamic> toJson() => {
    'white': white,
    'black': black,
    'event': event,
    'year': year,
    'result': result,
    'moves': moves.join(' '),
    'text': text,
    'source': source,
    'opening': opening,
  };

  String get players => '$white - $black';

  String get details => [
    if (event.isNotEmpty) event,
    if (year != null) '$year',
    if (result != '*') result.replaceAll('1/2-1/2', 'patta'),
  ].join(', ');

  /// Le posizioni dell'apertura: bastano le prime mosse.
  late final List<String> _keys = positionsOf(moves.take(40).toList());

  /// Tutte le posizioni della partita.
  List<String> get positions => positionsOf(moves);

  Opening? openingIn(OpeningBook book) =>
      book.byName(opening) ?? book.recognize(_keys);

  bool belongsTo(Opening target, OpeningBook book) {
    final own = openingIn(book);
    return own == target ||
        (own?.isUnder(target) ?? false) ||
        _keys.contains(target.main.key);
  }
}
