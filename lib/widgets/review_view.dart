import 'package:chessboard_explorer/helper/opening_review.dart';
import 'package:chessboard_explorer/helper/opening_theory.dart';
import 'package:chessboard_explorer/helper/position_evaluator.dart';
import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:chessboard_explorer/helper/studied_games.dart';
import 'package:chessboard_explorer/models/opening_book.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/material.dart';

/// Cosa rivedere: le mosse che peggiorano la posizione e quelle con cui il
/// giocatore esce dalle linee note.
class ReviewView extends StatefulWidget {
  final StudiedGames studied;
  final Opening? opening; // null = tutte le partite
  final List<bool> colors; // true = col Bianco

  /// Mostra sulla scacchiera la linea, fino alla mossa compresa.
  final void Function(List<String> moves) onOpen;
  final PositionEvaluator? evaluator;

  const ReviewView({
    super.key,
    required this.studied,
    required this.colors,
    required this.onOpen,
    this.opening,
    this.evaluator,
  });

  @override
  State<ReviewView> createState() => _ReviewViewState();
}

class _ReviewViewState extends State<ReviewView>
    with AutomaticKeepAliveClientMixin {
  static const _requestsPerRun = 40;
  static const _shownAtFirst = 10;

  late final _evaluator = widget.evaluator ?? PositionEvaluator();
  late final List<List<PlayerMove>> _toReview;
  TheoryExits? _exits;
  OpeningTheory? _theory;
  bool _failed = false;

  List<JudgedMove> _mistakes = const [];
  int _judged = 0;
  int _unknown = 0;
  int _waiting = 0;
  int? _requests; // richieste fatte nel controllo in corso
  bool _stop = false;
  String? _error;
  bool _allMistakes = false;
  bool _allExits = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final theory = await OpeningTheory.load(widget.studied.book);
      if (!mounted) return;
      final exits = findTheoryExits(
        widget.studied,
        theory,
        opening: widget.opening,
        colors: widget.colors,
      );
      _toReview = movesToReview(
        widget.studied,
        opening: widget.opening,
        colors: widget.colors,
      );
      await _judge(allowed: 0); // quello che è già stato scaricato
      if (!mounted) return;
      setState(() {
        _theory = theory;
        _exits = exits;
      });
    } catch (e) {
      debugPrint('Errore nella revisione: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  /// Giudica le mosse con le valutazioni salvate e, finché [allowed] lo
  /// permette, con quelle chieste a Lichess.
  Future<void> _judge({required int allowed}) async {
    final box = await _evaluator.open();
    var requests = 0;
    Future<Evaluation?> evaluate(String key) async {
      final known = _evaluator.cached(box, key);
      if (known != null) return known;
      if (requests >= allowed || _stop || !mounted) return null;
      requests++;
      if (mounted) setState(() => _requests = requests);
      return _evaluator.fetch(box, key);
    }

    final mistakes = <JudgedMove>[];
    var judged = 0, unknown = 0, waiting = 0;
    Object? error;
    for (final moves in _toReview) {
      try {
        final result = await judgeMoves(moves, evaluate);
        mistakes.addAll(result.judged.where((j) => j.isMistake));
        judged += result.judged.length;
        unknown += result.unknown;
        waiting += result.waiting;
      } on EvaluationException catch (e) {
        error ??= e;
        requests = allowed; // il resto si legge solo dalle risposte salvate
        waiting += moves.length;
      }
    }
    if (!mounted) return;
    setState(() {
      _mistakes = mistakes..sort((a, b) => b.cost.compareTo(a.cost));
      _judged = judged;
      _unknown = unknown;
      _waiting = waiting;
      _error = error?.toString();
    });
  }

  Future<void> _check() async {
    setState(() {
      _stop = false;
      _error = null;
      _requests = 0;
    });
    try {
      await _judge(allowed: _requestsPerRun);
    } catch (e) {
      debugPrint('Errore nel controllo: $e');
      if (mounted) setState(() => _error = 'Controllo non riuscito, riprova');
    } finally {
      if (mounted) setState(() => _requests = null);
    }
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Text(text, style: const TextStyle(fontSize: 13)),
  );

  Widget _tile(PlayerMove move, {required String title, required String hint}) {
    final opening = widget.studied.book.recognize(positionsOf(move.line));
    return ListTile(
      title: Text(title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(hint),
          if (opening != null) Text(opening.name),
          if (move.line.isNotEmpty)
            Text(
              'Dopo ${numberedMoves(move.line)}',
              style: const TextStyle(fontSize: 12),
            ),
          const SizedBox(height: 4),
          Text(scoreLabel(move.results)),
          const SizedBox(height: 4),
          ResultBar(results: move.results),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => widget.onOpen([...move.line, move.san]),
    );
  }

  Widget _mistakeTile(JudgedMove judged) {
    final move = judged.move;
    final best = sanOfUci(move.key, judged.bestUci);
    final loss = (judged.loss / 100).toStringAsFixed(1).replaceAll('.', ',');
    return _tile(
      move,
      title: '${move.label}  ${judged.severity} (-$loss)',
      hint: best == null ? '' : 'Meglio ${move.numbered(best)}',
    );
  }

  Widget _exitTile(PlayerMove move) => _tile(
    move,
    title: move.label,
    hint:
        'Linee note: '
        '${_theory!.movesAt(move.key).take(3).map(move.numbered).join(', ')}',
  );

  List<Widget> _limited<T>(
    List<T> items,
    Widget Function(T) tile, {
    required bool all,
    required VoidCallback onAll,
  }) => [
    for (final item in all ? items : items.take(_shownAtFirst)) tile(item),
    if (!all && items.length > _shownAtFirst)
      TextButton(
        onPressed: onAll,
        child: Text('Mostra tutte (${items.length})'),
      ),
  ];

  Widget _checkButton() {
    final requests = _requests;
    if (requests != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: LinearProgressIndicator(value: requests / _requestsPerRun),
            ),
            const SizedBox(width: 12),
            Text('$requests di $_requestsPerRun'),
            TextButton(
              onPressed: _stop ? null : () => setState(() => _stop = true),
              child: const Text('Ferma'),
            ),
          ],
        ),
      );
    }
    if (_waiting == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          icon: const Icon(Icons.fact_check_outlined),
          label: Text(
            _judged + _unknown == 0 ? 'Controlla le mosse' : 'Controlla altre',
          ),
          onPressed: _check,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final exits = _exits;
    if (exits == null) {
      return Center(
        child: _failed
            ? const Text('Impossibile rivedere le partite')
            : const CircularProgressIndicator(),
      );
    }
    final name = widget.studied.username;
    final error = _error;
    final checked = _judged + _unknown;
    return ListView(
      children: [
        _heading('Mosse che peggiorano la posizione'),
        _note(
          checked == 0
              ? 'Confronta le mosse di $name nelle prime '
                    '${reviewedPlies ~/ 2} mosse con le valutazioni di '
                    'Stockfish su Lichess, dalle posizioni più frequenti. '
                    'A Lichess arrivano solo le posizioni, non i nomi.'
              : 'Mosse controllate: $_judged, senza valutazione: $_unknown, '
                    'da controllare: $_waiting.',
        ),
        _checkButton(),
        if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_judged > 0 && _mistakes.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Nessun errore fra le mosse controllate.'),
          ),
        ..._limited(
          _mistakes,
          _mistakeTile,
          all: _allMistakes,
          onAll: () => setState(() => _allMistakes = true),
        ),
        const Divider(height: 32),
        _heading('Dove esce dalle linee note'),
        _note(
          'Esce per primo $name in ${exits.byPlayer} partite, '
          'l\'avversario in ${exits.byOpponent}. In ${exits.followed} la linea '
          'nota finisce prima. Uscire non è per forza un errore: guarda anche '
          'i risultati.',
        ),
        ..._limited(
          exits.moves,
          _exitTile,
          all: _allExits,
          onAll: () => setState(() => _allExits = true),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
