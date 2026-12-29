import 'dart:convert';
import 'dart:io';

import 'package:chess/chess.dart' as ch;
import 'package:chessboard_explorer/helper/graph_helper.dart';
import 'package:chessboard_explorer/helper/local_storage_helper.dart';
import 'package:chessboard_explorer/models/chess_graph.dart';
import 'package:chessboard_explorer/models/edge.dart';
import 'package:chessboard_explorer/models/exploration.dart';
import 'package:chessboard_explorer/models/exploration_statistics.dart';
import 'package:chessboard_explorer/models/position_node.dart';
import 'package:chessboard_explorer/models/user_data.dart';
import 'package:chessboard_explorer/models/user_graph_data.dart';
import 'package:chessboard_explorer/utils/graph_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

/// Gioca [moves] partendo da [from] e restituisce l'id del nodo finale.
String play(ChessGraph graph, List<String> moves, [String from = 'root']) {
  var id = from;
  for (final move in moves) {
    final game = ch.Chess.fromFEN(graph.getNode(id)!.fen);
    expect(game.move(move), isTrue, reason: 'mossa illegale: $move');
    id = applyMoveToGraph(graph, id, game.fen);
  }
  graph.updateLastPosition(id);
  return id;
}

/// Come ExplorationScreen: fonde nel grafo globale, aggiorna la lista, salva.
Future<void> saveInExploration(UserGraphData data, Exploration e) async {
  mergeGraphInto(data.globalGraph, e.graph);
  data.updateWith(
    explorations: [...data.explorations.where((x) => x.id != e.id), e],
  );
  await saveUserGraphData(data);
}

List<String> names(UserGraphData data) =>
    data.explorations.map((e) => e.name).toList();

void main() {
  late Directory dir;

  /// Chiude e riapre gli archivi, poi carica come all'avvio dell'app.
  Future<UserGraphData> restart() async {
    await Hive.close();
    Hive.init(dir.path);
    await Hive.openBox('userGraph');
    return loadUserGraphData();
  }

  setUpAll(() {
    Hive.registerAdapter(EdgeAdapter());
    Hive.registerAdapter(PositionNodeAdapter());
    Hive.registerAdapter(ChessGraphAdapter());
    Hive.registerAdapter(ExplorationAdapter());
    Hive.registerAdapter(UserGraphDataAdapter());
    Hive.registerAdapter(UserDataAdapter());
    Hive.registerAdapter(ExplorationStatisticsAdapter());
  });

  setUp(() async => dir = await Directory.systemTemp.createTemp('chess_test'));

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test(
    'una nuova esplorazione dopo il riavvio conserva le precedenti',
    () async {
      var data = await restart();
      final a = generateNewExploration('A');
      final d4 = play(a.graph, ['d4']);
      await saveInExploration(data, a);

      data = await restart();
      expect(names(data), ['A']);
      final b = generateNewExploration('B');
      play(b.graph, ['c4']);
      await saveInExploration(data, b);

      data = await restart();
      expect(names(data), ['A', 'B']);
      expect(data.globalGraph.getNode(d4), isNotNull);
    },
  );

  test("un'esplorazione eliminata non ritorna", () async {
    var data = await restart();
    final a = generateNewExploration('A');
    play(a.graph, ['d4']);
    await saveInExploration(data, a);

    await deleteExploration(data, a.id);
    final b = generateNewExploration('B');
    play(b.graph, ['c4']);
    await saveInExploration(data, b);

    expect(names(data), ['B']);
    data = await restart();
    expect(names(data), ['B']);
  });

  test("le mosse nel grafo principale dopo un'esplorazione restano", () async {
    var data = await restart();
    final mainGraph = data.globalGraph; // tenuto dalla schermata principale
    final e4 = play(mainGraph, ['e4']);
    await saveUserGraphData(data);

    final a = generateNewExploration('A');
    play(a.graph, ['d4']);
    await saveInExploration(data, a);

    final e5 = play(mainGraph, ['e5'], e4);
    await saveUserGraphData(data);

    data = await restart();
    expect(data.globalGraph.getNode(e5), isNotNull);
    expect(data.globalGraph.lastVisitedNodeId, e5);
  });

  group('vecchio archivio', () {
    test('viene unito a userData, con copia di riserva', () async {
      var data = await restart();
      final a = generateNewExploration('A');
      final d4 = play(a.graph, ['d4']);
      await saveInExploration(data, a);

      final deleted = generateNewExploration('Eliminata');
      final old = UserGraphData(
        globalGraph: getEmptyGraph(),
        explorations: [deleted],
      );
      final e4 = play(old.globalGraph, ['e4']);
      final json = jsonEncode(old.toJson());
      await Hive.box('userGraph').put('graph', json);

      data = await restart();
      expect(data.globalGraph.getNode(d4), isNotNull);
      expect(data.globalGraph.getNode(e4), isNotNull);
      expect(data.globalGraph.lastVisitedNodeId, e4);
      expect(names(data), ['A']);
      expect(Hive.box('userGraph').get('graph'), isNull);
      expect(Hive.box('userGraph').get('graph_backup'), json);
    });

    test('viene recuperato anche se userData non esiste', () async {
      await restart();
      final old = UserGraphData(globalGraph: getEmptyGraph());
      final e4 = play(old.globalGraph, ['e4']);
      await Hive.box('userGraph').put('graph', jsonEncode(old.toJson()));

      await restart();
      final data = await restart();
      expect(data.globalGraph.getNode(e4), isNotNull);
    });

    test('se illeggibile non viene toccato', () async {
      await restart();
      await Hive.box('userGraph').put('graph', '{rotto');
      final data = await restart();
      expect(data.globalGraph.nodes.keys, ['root']);
      expect(Hive.box('userGraph').get('graph'), '{rotto');
    });
  });

  test('la fusione conserva tutte le strade verso la stessa posizione', () {
    final target = getEmptyGraph();
    final end = play(target, ['Nf3', 'Nf6', 'Nc3']);
    final source = getEmptyGraph();
    expect(play(source, ['Nc3', 'Nf6', 'Nf3']), end);

    mergeGraphInto(target, source);
    mergeGraphInto(target, source); // ripeterla non crea doppioni
    expect(target.getNode(end)!.incomingEdges, hasLength(2));
  });
}
