enum GameResult { win, draw, loss }

/// Una partita scaricata da un'altra piattaforma, vista dall'utente.
class ImportedGame {
  final String url;
  final DateTime playedAt;
  final bool userIsWhite;
  final GameResult result; // dal punto di vista dell'utente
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
      userRating: json['userRating'],
      opponentRating: json['opponentRating'],
      timeClass: json['timeClass'] ?? '',
      opening: json['opening'] ?? '',
      moves: moves.isEmpty ? [] : moves.split(' '),
    );
  }
}

/// Le partite dell'utente contro un avversario.
class GameCollection {
  final String username;
  final String opponent;
  final List<ImportedGame> games; // dalla più recente
  final Set<String> completedMonths; // 'AAAA/MM' da non riscaricare
  final DateTime? syncedAt; // null: importazione mai arrivata in fondo

  GameCollection({
    required this.username,
    required this.opponent,
    this.games = const [],
    this.completedMonths = const {},
    this.syncedAt,
  });

  String get id =>
      'chess.com:${username.toLowerCase()}:${opponent.toLowerCase()}';

  GameCollection copyWith({
    List<ImportedGame>? games,
    Set<String>? completedMonths,
    DateTime? syncedAt,
  }) => GameCollection(
    username: username,
    opponent: opponent,
    games: games ?? this.games,
    completedMonths: completedMonths ?? this.completedMonths,
    syncedAt: syncedAt ?? this.syncedAt,
  );

  Map<String, dynamic> toJson() => {
    'username': username,
    'opponent': opponent,
    'games': games.map((g) => g.toJson()).toList(),
    'completedMonths': completedMonths.toList(),
    'syncedAt': syncedAt?.toUtc().toIso8601String(),
  };

  factory GameCollection.fromJson(Map<String, dynamic> json) => GameCollection(
    username: json['username'],
    opponent: json['opponent'],
    games: (json['games'] as List)
        .map((g) => ImportedGame.fromJson(g))
        .toList(),
    completedMonths: Set<String>.from(json['completedMonths']),
    syncedAt: json['syncedAt'] == null
        ? null
        : DateTime.parse(json['syncedAt']).toLocal(),
  );
}
