enum GameResult { win, draw, loss }

/// Una partita scaricata da un'altra piattaforma, vista dal giocatore studiato
/// (nelle raccolte contro una persona è l'utente).
class ImportedGame {
  final String url;
  final DateTime playedAt;
  final bool userIsWhite;
  final GameResult result; // dal punto di vista del giocatore
  final String opponent;
  final int? userRating;
  final int? opponentRating;
  final String timeClass; // bullet, blitz, rapid, daily
  final String opening;
  final List<String> moves; // mosse in notazione SAN

  ImportedGame({
    required this.url,
    required this.playedAt,
    required this.userIsWhite,
    required this.result,
    required this.moves,
    this.opponent = '',
    this.userRating,
    this.opponentRating,
    this.timeClass = '',
    this.opening = '',
  });

  Map<String, dynamic> toJson() => {
    'url': url,
    'playedAt': playedAt.toUtc().toIso8601String(),
    'userIsWhite': userIsWhite,
    'result': result.name,
    'opponent': opponent,
    'userRating': userRating,
    'opponentRating': opponentRating,
    'timeClass': timeClass,
    'opening': opening,
    'moves': moves.join(' '),
  };

  factory ImportedGame.fromJson(Map<String, dynamic> json) {
    final moves = json['moves'] as String;
    return ImportedGame(
      url: json['url'],
      playedAt: DateTime.parse(json['playedAt']).toLocal(),
      userIsWhite: json['userIsWhite'],
      result: GameResult.values.byName(json['result']),
      opponent: json['opponent'] ?? '',
      userRating: json['userRating'],
      opponentRating: json['opponentRating'],
      timeClass: json['timeClass'] ?? '',
      opening: json['opening'] ?? '',
      moves: moves.isEmpty ? [] : moves.split(' '),
    );
  }
}

/// Una raccolta di partite importate. Le partite stanno a parte, mese per mese
/// (vedi game_collection_storage.dart): qui c'è solo il riepilogo.
class GameCollection {
  final String username;
  final String opponent; // vuoto: tutti gli avversari
  final String? fromMonth; // 'AAAA/MM', null: dall'inizio
  final Set<String> completedMonths; // da non riscaricare
  final Map<String, List<int>> monthResults; // vinte, patte, perse
  final DateTime? syncedAt; // null: importazione mai arrivata in fondo

  GameCollection({
    required this.username,
    this.opponent = '',
    this.fromMonth,
    this.completedMonths = const {},
    this.monthResults = const {},
    this.syncedAt,
  });

  String get id =>
      'chess.com:${username.toLowerCase()}:${opponent.toLowerCase()}';

  bool get isSinglePlayer => opponent.isEmpty;

  String get title => isSinglePlayer
      ? 'Tutte le partite di $username'
      : '$username contro $opponent';

  int _sum(int i) => monthResults.values.fold(0, (sum, r) => sum + r[i]);
  int get wins => _sum(0);
  int get draws => _sum(1);
  int get losses => _sum(2);
  int get total => wins + draws + losses;

  /// La stessa raccolta dopo aver letto le partite di un mese.
  GameCollection withMonth(
    String month,
    List<ImportedGame> games, {
    required bool completed,
  }) {
    int count(GameResult r) => games.where((g) => g.result == r).length;
    return _copy(
      completedMonths: {...completedMonths, if (completed) month},
      monthResults: {
        ...monthResults,
        month: [
          count(GameResult.win),
          count(GameResult.draw),
          count(GameResult.loss),
        ],
      }..removeWhere((_, r) => r.every((n) => n == 0)),
    );
  }

  GameCollection synced(DateTime at) => _copy(syncedAt: at);

  /// Allarga il periodo, se quello richiesto comincia prima.
  GameCollection extendedTo(String? month) {
    if (fromMonth == null) return this;
    final earlier = month == null || month.compareTo(fromMonth!) < 0;
    return earlier
        ? GameCollection(
            username: username,
            opponent: opponent,
            fromMonth: month,
            completedMonths: completedMonths,
            monthResults: monthResults,
          )
        : this;
  }

  GameCollection _copy({
    Set<String>? completedMonths,
    Map<String, List<int>>? monthResults,
    DateTime? syncedAt,
  }) => GameCollection(
    username: username,
    opponent: opponent,
    fromMonth: fromMonth,
    completedMonths: completedMonths ?? this.completedMonths,
    monthResults: monthResults ?? this.monthResults,
    syncedAt: syncedAt ?? this.syncedAt,
  );

  Map<String, dynamic> toJson() => {
    'username': username,
    'opponent': opponent,
    'fromMonth': fromMonth,
    'completedMonths': completedMonths.toList(),
    'monthResults': monthResults,
    'syncedAt': syncedAt?.toUtc().toIso8601String(),
  };

  factory GameCollection.fromJson(Map<String, dynamic> json) => GameCollection(
    username: json['username'],
    opponent: json['opponent'],
    fromMonth: json['fromMonth'],
    completedMonths: Set<String>.from(json['completedMonths']),
    monthResults: {
      for (final MapEntry(:key, :value)
          in (json['monthResults'] as Map? ?? const {}).entries)
        key as String: List<int>.from(value),
    },
    syncedAt: json['syncedAt'] == null
        ? null
        : DateTime.parse(json['syncedAt']).toLocal(),
  );
}
