import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/models/opening_sheet.dart';
import 'package:flutter/services.dart';

/// Una posizione con un nome nell'elenco delle aperture.
class NamedPosition {
  final String eco;
  final String name;
  final List<String> moves;
  final String key;

  const NamedPosition(this.eco, this.name, this.moves, this.key);
}

/// Un'apertura o una sua variante. I nomi hanno la forma
/// "Famiglia: Variante, Sottovariante".
class Opening {
  final String name;
  final Opening? parent;
  final List<Opening> children = [];
  final List<NamedPosition> _positions = [];
  late final NamedPosition main = _findMain();

  /// L'ultima parte del nome: "Panov Attack".
  final String shortName;

  Opening(this.name, this.shortName, this.parent);

  bool isUnder(Opening other) =>
      parent != null && (parent == other || parent!.isUnder(other));

  Opening get family => parent?.family ?? this;

  List<String> get moves => main.moves;

  /// La linea più corta; se il nome esiste solo con una sottovariante, la sua.
  NamedPosition _findMain() =>
      (_positions.isNotEmpty ? _positions : children.map((c) => c.main)).reduce(
        (a, b) => b.moves.length < a.moves.length ? b : a,
      );
}

/// L'elenco delle aperture e le schede di studio.
class OpeningBook {
  final _byName = <String, Opening>{};
  final _byKey = <String, Opening>{};
  final Map<String, OpeningSheet> _sheets;

  static Future<OpeningBook>? _loading;

  static Future<OpeningBook> load() => _loading ??= _load();

  static Future<OpeningBook> _load() async {
    try {
      return OpeningBook.parse(
        await rootBundle.loadString('assets/openings/openings.tsv'),
        await rootBundle.loadString('assets/openings/sheets.json'),
      );
    } catch (_) {
      _loading = null; // un errore non deve restare per tutta la sessione
      rethrow;
    }
  }

  OpeningBook.parse(String openings, String sheets)
    : _sheets = parseSheets(sheets) {
    final rows = [
      for (final line in openings.split('\n'))
        if (line.isNotEmpty) line.trimRight().split('\t'),
    ];
    _names = {for (final row in rows) row[1]};
    for (final [eco, name, moves, key] in rows) {
      final opening = _opening(name);
      opening._positions.add(NamedPosition(eco, name, moves.split(' '), key));
      _byKey[key] = opening;
    }
  }

  late final Set<String> _names;

  /// L'elenco abbrevia alcune varianti quando ne nomina le sottovarianti:
  /// "Advance, Short Variation" sta sotto "Advance Variation".
  String _fullName(String name) {
    if (_names.contains(name)) return name;
    if (_names.contains('$name Variation')) return '$name Variation';
    return const {
          'Caro-Kann Defense: Panov-Botvinnik':
              'Caro-Kann Defense: Panov Attack',
        }[name] ??
        name;
  }

  Opening _opening(String name) => _byName.putIfAbsent(name, () {
    final colon = name.indexOf(': ');
    final comma = name.lastIndexOf(', ');
    final cut = colon < 0 ? -1 : (comma > colon ? comma : colon);
    final parent = cut < 0 ? null : _opening(_fullName(name.substring(0, cut)));
    final opening = Opening(
      name,
      name.substring(cut < 0 ? 0 : cut + 2),
      parent,
    );
    parent?.children.add(opening);
    return opening;
  });

  Iterable<Opening> get all => _byName.values;

  late final List<Opening> families =
      all.where((o) => o.parent == null).toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  Map<String, Opening> get byPosition => _byKey;

  /// Tutte le linee dell'elenco, con l'apertura a cui portano.
  late final List<({Opening opening, List<String> moves})> entries = [
    for (final opening in all)
      for (final position in opening._positions)
        (opening: opening, moves: position.moves),
  ];

  Iterable<List<String>> get lines => entries.map((e) => e.moves);

  Opening? byName(String name) => _byName[name];

  OpeningSheet? sheetOf(Opening opening) => _sheets[opening.name];

  Iterable<OpeningSheet> get sheets => _sheets.values;

  /// Le mosse con cui presentare l'apertura.
  List<String> movesOf(Opening opening) =>
      sheetOf(opening)?.moves ?? opening.moves;

  /// L'apertura di un percorso: l'ultima posizione che ha un nome.
  Opening? recognize(List<String> keys) {
    for (final key in keys.reversed) {
      final opening = _byKey[key];
      if (opening != null) return opening;
    }
    return null;
  }

  /// Le altre famiglie che nascono da questa: quelle che ne continuano le
  /// mosse, tolte quelle che passano prima da un'altra famiglia dell'elenco.
  List<Opening> familiesFrom(Opening opening) {
    bool extendsLine(Opening a, Opening b) =>
        a.moves.length > b.moves.length &&
        b.moves.indexed.every((m) => a.moves[m.$1] == m.$2);
    final reached = families
        .where((f) => f != opening.family && extendsLine(f, opening))
        .toList();
    return reached
        .where((f) => !reached.any((other) => extendsLine(f, other)))
        .toList();
  }

  /// Aperture il cui nome, anche italiano, contiene tutte le parole cercate.
  List<Opening> search(String text, {int limit = 60}) {
    final words = _plain(text).split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    final found =
        all.where((o) {
          final italian = italianNames[o.family.name] ?? '';
          final name = _plain('${o.name} $italian');
          return words.every(name.contains);
        }).toList()..sort((a, b) {
          final byDepth = _depth(a).compareTo(_depth(b));
          return byDepth != 0 ? byDepth : a.name.compareTo(b.name);
        });
    return found.take(limit).toList();
  }

  static int _depth(Opening o) => o.parent == null ? 0 : 1 + _depth(o.parent!);

  static String _plain(String text) {
    const from = 'áàäåãéèëíìïóòöőøúùüűñçšćč';
    const to = 'aaaaaeeeiiiooooouuuuncscc';
    final buffer = StringBuffer();
    for (final char in text.toLowerCase().split('')) {
      final i = from.indexOf(char);
      if (i >= 0) {
        buffer.write(to[i]);
      } else if (RegExp(r'[a-z0-9]').hasMatch(char)) {
        buffer.write(char);
      } else if (!"'’".contains(char)) {
        buffer.write(' ');
      }
    }
    return buffer.toString();
  }
}

/// Le aperture più note, divise come nei manuali secondo le prime mosse.
const famousOpenings = [
  (
    title: 'Aperte: 1. e4 e5',
    names: [
      'Ruy Lopez',
      'Italian Game',
      'Scotch Game',
      'Four Knights Game',
      "Petrov's Defense",
      'Philidor Defense',
      'Vienna Game',
      "King's Gambit",
    ],
  ),
  (
    title: 'Semiaperte: 1. e4 e un\'altra risposta',
    names: [
      'Sicilian Defense',
      'French Defense',
      'Caro-Kann Defense',
      'Scandinavian Defense',
      'Pirc Defense',
      'Modern Defense',
      'Alekhine Defense',
      'Nimzowitsch Defense',
    ],
  ),
  (
    title: 'Chiuse: 1. d4 d5',
    names: [
      "Queen's Gambit",
      "Queen's Gambit Declined",
      "Queen's Gambit Accepted",
      'Slav Defense',
      'Semi-Slav Defense',
      'London System',
    ],
  ),
  (
    title: 'Semichiuse: 1. d4 e un\'altra risposta',
    names: [
      'Nimzo-Indian Defense',
      "Queen's Indian Defense",
      "King's Indian Defense",
      'Grünfeld Defense',
      'Catalan Opening',
      'Benoni Defense',
      'Dutch Defense',
    ],
  ),
  (
    title: 'Di fianco: altre prime mosse',
    names: [
      'English Opening',
      'Réti Opening',
      'Bird Opening',
      'Nimzo-Larsen Attack',
    ],
  ),
];

const italianNames = {
  'Ruy Lopez': 'Spagnola',
  'Italian Game': 'Italiana',
  'Scotch Game': 'Scozzese',
  'Four Knights Game': 'Quattro cavalli',
  "Petrov's Defense": 'Russa o Petrov',
  'Philidor Defense': 'Difesa Philidor',
  'Vienna Game': 'Viennese',
  "King's Gambit": 'Gambetto di re',
  "King's Pawn Game": 'Partita di pedone di re',
  "King's Knight Opening": 'Apertura di cavallo di re',
  'Sicilian Defense': 'Siciliana',
  'French Defense': 'Francese',
  'Caro-Kann Defense': 'Difesa Caro-Kann',
  'Scandinavian Defense': 'Scandinava',
  'Pirc Defense': 'Difesa Pirc',
  'Modern Defense': 'Difesa moderna',
  'Alekhine Defense': 'Difesa Alekhine',
  'Nimzowitsch Defense': 'Difesa Nimzowitsch',
  "Queen's Pawn Game": 'Partita di pedone di donna',
  "Queen's Gambit": 'Gambetto di donna',
  "Queen's Gambit Declined": 'Gambetto di donna rifiutato',
  "Queen's Gambit Accepted": 'Gambetto di donna accettato',
  'Slav Defense': 'Slava',
  'Semi-Slav Defense': 'Semi-slava',
  'London System': 'Sistema Londra',
  'Nimzo-Indian Defense': 'Nimzo-indiana',
  "Queen's Indian Defense": 'Ovest-indiana',
  "King's Indian Defense": 'Est-indiana',
  'Grünfeld Defense': 'Difesa Grünfeld',
  'Catalan Opening': 'Catalana',
  'Benoni Defense': 'Difesa Benoni',
  'Dutch Defense': 'Olandese',
  'English Opening': 'Inglese',
  'Réti Opening': 'Apertura Réti',
  'Bird Opening': 'Apertura Bird',
  'Nimzo-Larsen Attack': 'Attacco Nimzo-Larsen',
};

/// Le mosse di [moves] che vengono dopo quelle di [base], numerate; tutte se
/// la linea è diversa: "3. e5", "4...Bf5".
String movesAfter(List<String> moves, List<String> base) {
  final continues =
      moves.length > base.length &&
      base.indexed.every((m) => moves[m.$1] == m.$2);
  if (!continues) return numberedMoves(moves);
  return numberedFrom(base.length, moves.sublist(base.length)).join(' ');
}
