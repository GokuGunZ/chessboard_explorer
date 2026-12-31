import 'dart:async';
import 'dart:convert';

import 'package:chessboard_explorer/helper/position_helper.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;

const evaluationsBox = 'evaluations';

/// Errore da mostrare all'utente così com'è.
class EvaluationException implements Exception {
  final String message;
  const EvaluationException(this.message);

  @override
  String toString() => message;
}

/// Le mosse migliori di una posizione, in centesimi di pedone dal lato del
/// Bianco. Vuota se Lichess non ha ancora valutato la posizione.
class Evaluation {
  final List<({String uci, int score})> lines;

  const Evaluation(this.lines);

  int? get score => lines.isEmpty ? null : lines.first.score;

  int? scoreOf(String uci) {
    for (final line in lines) {
      if (line.uci == uci) return line.score;
    }
    return null;
  }
}

/// Legge le valutazioni di Stockfish già calcolate da Lichess e le conserva.
/// Lichess chiede una richiesta alla volta: chi chiama aspetta la risposta.
class PositionEvaluator {
  static const _userAgent = 'chess-games-importer/1.0';
  static const _mate = 1000; // oltre questo valore la differenza non conta
  static const _minDepth = 20;
  static const _retryAfter = Duration(days: 30);

  final http.Client client;
  final Duration pause;
  final DateTime Function() now;

  PositionEvaluator({
    http.Client? client,
    this.pause = const Duration(milliseconds: 700),
    this.now = DateTime.now,
  }) : client = client ?? http.Client();

  Future<Box<String>> open() => Hive.openBox<String>(evaluationsBox);

  /// La valutazione già scaricata, o null se è ancora da chiedere.
  Evaluation? cached(Box<String> box, String key) {
    final value = box.get(key);
    if (value == null) return null;
    if (value.startsWith('?')) {
      final asked = DateTime.parse(value.substring(1));
      return now().difference(asked) > _retryAfter
          ? null
          : const Evaluation([]);
    }
    return Evaluation([
      for (final line in value.split(' '))
        (uci: line.split(':')[0], score: int.parse(line.split(':')[1])),
    ]);
  }

  Future<Evaluation> fetch(Box<String> box, String key) async {
    await Future.delayed(pause);
    final http.Response response;
    try {
      response = await client
          .get(
            Uri.https('lichess.org', '/api/cloud-eval', {
              'fen': fenFromKey(key),
              'multiPv': '5',
            }),
            // Nel browser l'intestazione è riservata: la mette lui
            headers: kIsWeb ? null : {'User-Agent': _userAgent},
          )
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const EvaluationException(
        'Lichess non risponde, riprova più tardi',
      );
    } on http.ClientException {
      throw const EvaluationException(
        'Connessione non riuscita: controlla la rete e riprova',
      );
    }
    final lines = switch (response.statusCode) {
      200 => _parse(response.body),
      404 => const <({String uci, int score})>[],
      429 => throw const EvaluationException(
        'Lichess chiede di rallentare: riprova tra qualche minuto',
      ),
      final code => throw EvaluationException('Lichess ha risposto $code'),
    };
    await box.put(
      key,
      lines.isEmpty
          ? '?${now().toIso8601String()}'
          : lines.map((l) => '${l.uci}:${l.score}').join(' '),
    );
    return Evaluation(lines);
  }

  static List<({String uci, int score})> _parse(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    if ((json['depth'] as int) < _minDepth) return const [];
    return [
      for (final line in json['pvs'] as List)
        (
          uci: (line['moves'] as String).split(' ').first,
          score: line['mate'] != null
              ? (line['mate'] as int).sign * _mate
              : (line['cp'] as int).clamp(-_mate, _mate),
        ),
    ];
  }
}
