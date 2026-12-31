import 'package:chessboard_explorer/helper/opening_theory.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/studied_games.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:flutter/foundation.dart';

/// Una variante raggiungibile dalla posizione [from] con [moves].
class Variation {
  final Opening? opening;
  final String from;
  final int ply; // semimosse già giocate in [from]
  final List<String> moves;

  Variation(this.opening, this.from, this.ply, this.moves);

  late final List<String> keys = positionsOf(moves, from: from);

  String get key => keys.last;

  /// Le case dell'ultima mossa, da accendere sulla scacchiera.
  late final Set<int> squares = changedSquares(keys[keys.length - 2], key);

  late final List<String> labels = numberedFrom(ply, moves);
}

/// Un livello del grafo: da dove parte, quali strade ha e quale è stata presa.
class ExploredLayer {
  final int from; // semimossa da cui si diramano le strade
  final List<Variation> variations;
  final Variation? chosen; // null nell'ultimo livello
  final int? chosenPly;

  const ExploredLayer(this.from, this.variations, this.chosen, this.chosenPly);
}

/// Il percorso esplorato fra le aperture. Scacchiera, titolo, varianti e grafo
/// leggono tutti da qui, così restano sincronizzati.
///
/// Tornando indietro le mosse successive restano: sono il ramo attivo.
/// Scegliendo un'altra strada vengono sostituite.
class OpeningExplorer extends ChangeNotifier {
  final OpeningBook book;
  final StudiedGames? games;
  OpeningTheory? _theory;

  // _keys e _openings hanno un elemento in più di _moves
  late List<String> _moves;
  late List<String> _keys;
  late List<Opening?> _openings;
  late int _current;

  // Da qui si esce tornando indietro
  late final int _entryPly;
  late final String _entryKey;

  _Lesson? _lesson;

  OpeningExplorer(this.book, Opening opening, {this.games}) {
    _setLine(book.movesOf(opening));
    _entryPly = _current;
    _entryKey = _keys.last;
  }

  List<String> get moves => _moves;
  int get current => _current;
  String get key => _keys[_current];
  bool get atEnd => _current == _moves.length;

  /// L'apertura della posizione corrente; mentre si guarda una linea della
  /// scheda resta quella da cui si è partiti. Null alla posizione iniziale.
  Opening? get opening => _lesson?.opening ?? _openings[_current];

  String? get lesson => _lesson?.title;

  bool get isReady => _theory != null;

  set theory(OpeningTheory theory) {
    _theory = theory;
    notifyListeners();
  }

  void _setLine(List<String> moves, [int? current]) {
    _moves = moves;
    _keys = positionsOf(moves);
    _current = current ?? moves.length;
    _nameLine();
  }

  void _nameLine() {
    Opening? last;
    _openings = [for (final key in _keys) last = book.byPosition[key] ?? last];
  }

  String keyAt(int ply) => _keys[ply];

  void goTo(int ply) {
    _current = ply;
    notifyListeners();
  }

  /// Gioca le mosse dalla posizione corrente. Se il ramo attivo le contiene già
  /// ci si torna, altrimenti lo sostituiscono.
  void play(List<String> moves) {
    final keys = positionsOf(moves, from: key);
    final end = _current + moves.length;
    final onBranch =
        end <= _moves.length &&
        [
          for (var i = 1; i < keys.length; i++) i,
        ].every((i) => _keys[_current + i] == keys[i]);
    if (!onBranch) {
      _lesson = null;
      _moves = [..._moves.take(_current), ...moves];
      _keys = [..._keys.take(_current + 1), ...keys.skip(1)];
      _nameLine();
    }
    goTo(end);
  }

  /// Mossa fatta trascinando un pezzo.
  void playTo(String key) {
    final san = sanBetween(this.key, key);
    if (san != null) play([san]);
  }

  /// Porta all'apertura, passando dal percorso attuale se possibile.
  void open(Opening opening) {
    closeLesson();
    final target = book.movesOf(opening);
    final keys = positionsOf(target);
    final passed = _keys.indexOf(keys.last);
    final joined = keys.indexOf(key);
    if (passed >= 0) return goTo(passed);
    if (joined >= 0) return play(target.sublist(joined));
    _setLine(target);
    notifyListeners();
  }

  /// Mostra una linea senza cambiare apertura, per poter leggere il testo.
  void study(String title, List<String> moves, int ply) {
    closeLesson();
    _lesson = _Lesson(title, opening, _moves, _current);
    _setLine(moves, ply);
    notifyListeners();
  }

  void closeLesson() {
    final lesson = _lesson;
    if (lesson == null) return;
    _lesson = null;
    _setLine(lesson.moves, lesson.ply);
    notifyListeners();
  }

  /// Il punto in cui torna il tasto indietro: dove è iniziata l'apertura
  /// precedente. Null quando si deve uscire dalla pagina.
  int? get _previousStop {
    final sameStart =
        _current > _entryPly &&
        _entryPly < _keys.length &&
        _keys[_entryPly] == _entryKey;
    if (!sameStart) return null;
    var ply = _current - 1;
    while (ply > _entryPly && _openings[ply] == _openings[_current]) {
      ply--;
    }
    if (_openings[ply] == _openings[_current]) return null;
    final previous = _openings[ply];
    while (ply > _entryPly && _openings[ply - 1] == previous) {
      ply--;
    }
    return ply;
  }

  bool get canGoBack => _lesson != null || _previousStop != null;

  void goBack() {
    if (_lesson != null) return closeLesson();
    final stop = _previousStop;
    if (stop != null) goTo(stop);
  }

  int _played(Opening opening) => games?.countIn(opening) ?? 0;

  /// Le varianti che nascono dalla posizione alla semimossa [ply], prima
  /// quella del ramo attivo, poi le più giocate e quelle con una scheda.
  List<Variation> variationsAt(int ply) {
    final theory = _theory;
    if (theory == null) return const [];
    final from = _keys[ply];
    final here = _openings[ply];
    final reached = <Opening, List<String>>{};
    for (final (index, at) in theory.passing(from)) {
      final (:opening, :moves) = book.entries[index];
      if (at == moves.length || opening == here) continue;
      if (here != null && here.isUnder(opening)) continue;
      final rest = moves.sublist(at);
      final known = reached[opening];
      if (known == null || rest.length < known.length) reached[opening] = rest;
    }

    bool startsWith(List<String> a, List<String> b) =>
        a.length > b.length && b.indexed.every((m) => a[m.$1] == m.$2);
    bool isNext(Opening opening, List<String> moves) {
      // Le sottovarianti si vedono dalla loro variante
      for (Opening? p = opening.parent; p != null; p = p.parent) {
        if (p != here && reached.containsKey(p)) return false;
      }
      if (here != null && opening.family == here.family) return true;
      // Delle altre famiglie, solo quelle che non passano da un'altra ancora
      if (here != null && opening.parent != null && moves.length > 2) {
        return false;
      }
      return !reached.entries.any(
        (o) => o.key.family != here?.family && startsWith(moves, o.value),
      );
    }

    final found = [
      for (final MapEntry(key: opening, value: moves) in reached.entries)
        if (isNext(opening, moves)) Variation(opening, from, ply, moves),
    ];
    final active = _activeAt(ply, {for (final v in found) v.opening!});
    int rank(Variation v) => v.opening == active ? 0 : 1;
    int sheet(Variation v) => book.sheetOf(v.opening!) == null ? 1 : 0;
    return found..sort((a, b) {
      for (final order in [
        rank(a).compareTo(rank(b)),
        _played(b.opening!).compareTo(_played(a.opening!)),
        sheet(a).compareTo(sheet(b)),
        a.moves.length.compareTo(b.moves.length),
      ]) {
        if (order != 0) return order;
      }
      return a.opening!.name.compareTo(b.opening!.name);
    });
  }

  /// Le varianti dell'apertura che si decidono prima della posizione corrente:
  /// partono dalla mossa in cui lasciano il percorso.
  List<Variation> get earlierVariations {
    final here = opening;
    if (here == null || !isReady) return const [];
    final reachable = {for (final v in variationsAt(_current)) v.opening};
    final found = <Variation>[];
    for (final child in here.children) {
      if (reachable.contains(child)) continue;
      final line = child.moves;
      var common = 0;
      while (common < _current &&
          common < line.length &&
          line[common] == _moves[common]) {
        common++;
      }
      if (common == line.length) continue;
      found.add(Variation(child, _keys[common], common, line.sublist(common)));
    }
    return found..sort((a, b) {
      final byPlayed = _played(b.opening!).compareTo(_played(a.opening!));
      if (byPlayed != 0) return byPlayed;
      final byPly = b.ply.compareTo(a.ply);
      return byPly != 0 ? byPly : a.opening!.name.compareTo(b.opening!.name);
    });
  }

  /// Segue una variante, tornando prima al punto da cui parte.
  void follow(Variation variation) {
    if (variation.ply != _current) _current = variation.ply;
    play(variation.moves);
  }

  /// La variante da cui si è tornati indietro: la più lontana del ramo attivo.
  Opening? _activeAt(int ply, Set<Opening> found) {
    for (var i = _keys.length - 1; i > ply; i--) {
      final opening = book.byPosition[_keys[i]];
      if (found.contains(opening)) return opening;
    }
    return null;
  }

  /// La variante del ramo attivo dopo la posizione corrente, se c'è.
  Opening? get activeVariation {
    final found = {for (final v in variationsAt(_current)) v.opening!};
    return _activeAt(_current, found);
  }

  /// I livelli del grafo, dalla posizione iniziale a quella corrente. Le strade
  /// non prese si vedono, ma non dove portano.
  List<ExploredLayer> get layers {
    final stops = [
      0,
      for (var i = 1; i <= _current; i++)
        if (_openings[i] != _openings[i - 1] || i == _current) i,
    ];
    return [
      for (var i = 1; i < stops.length; i++) _layer(stops[i - 1], stops[i]),
      ExploredLayer(_current, variationsAt(_current), null, null),
    ];
  }

  ExploredLayer _layer(int from, int to) {
    final chosen = Variation(
      _openings[to],
      _keys[from],
      from,
      _moves.sublist(from, to),
    );
    return ExploredLayer(
      from,
      [
        chosen,
        for (final v in variationsAt(from))
          // Quelle che continuano la strada presa stanno più sotto
          if (v.opening != chosen.opening && !v.keys.contains(chosen.key)) v,
      ],
      chosen,
      to,
    );
  }
}

class _Lesson {
  final String title;
  final Opening? opening;
  final List<String> moves;
  final int ply;

  const _Lesson(this.title, this.opening, this.moves, this.ply);
}
