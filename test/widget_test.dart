import 'dart:typed_data';

import 'package:chessboard_explorer/helper/local_storage_helper.dart';
import 'package:chessboard_explorer/models/chess_graph.dart';
import 'package:chessboard_explorer/models/edge.dart';
import 'package:chessboard_explorer/models/exploration.dart';
import 'package:chessboard_explorer/models/exploration_statistics.dart';
import 'package:chessboard_explorer/models/position_node.dart';
import 'package:chessboard_explorer/models/user_data.dart';
import 'package:chessboard_explorer/models/user_graph_data.dart';
import 'package:chessboard_explorer/screens/chess_board_screen.dart';
import 'package:chessboard_explorer/screens/chess_graph_screen.dart';
import 'package:chessboard_explorer/utils/graph_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_chess_board/flutter_chess_board.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

/// Trascina un pezzo da una casa all'altra, come fa l'utente.
Future<void> drag(WidgetTester tester, String from, String to) async {
  final board = tester.getRect(find.byType(ChessBoard));
  final side = board.width / 8;
  Offset center(String square) =>
      board.topLeft +
      Offset(
        (square.codeUnitAt(0) - 'a'.codeUnitAt(0) + 0.5) * side,
        (8 - int.parse(square[1]) + 0.5) * side,
      );
  await tester.dragFrom(center(from), center(to) - center(from));
  await tester.pumpAndSettle();
}

void main() {
  late UserGraphData data;

  setUpAll(() {
    Hive.registerAdapter(EdgeAdapter());
    Hive.registerAdapter(PositionNodeAdapter());
    Hive.registerAdapter(ChessGraphAdapter());
    Hive.registerAdapter(ExplorationAdapter());
    Hive.registerAdapter(UserGraphDataAdapter());
    Hive.registerAdapter(UserDataAdapter());
    Hive.registerAdapter(ExplorationStatisticsAdapter());
  });

  setUp(() async {
    // Archivio in memoria: nei test dei widget non si può attendere il disco
    await Hive.openBox<UserData>('userData', bytes: Uint8List(0));
    data = UserGraphData(globalGraph: getEmptyGraph());
  });

  tearDown(Hive.close);

  Future<void> open(WidgetTester tester) async {
    // Le proporzioni di un telefono: la scacchiera occupa tutta la larghezza
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ChessBoardScreen(userGraphData: data, graph: data.globalGraph),
      ),
    );
  }

  testWidgets('una mossa legale entra nel grafo e viene salvata', (
    tester,
  ) async {
    await open(tester);
    await drag(tester, 'e2', 'e4');

    expect(data.globalGraph.nodes, hasLength(2));
    final saved = (await loadUserData()).userGraphData.globalGraph;
    final last = saved.getNode(saved.lastVisitedNodeId!)!;
    expect(last.fen, contains('/4P3/'));
  });

  testWidgets('una mossa illegale non cambia nulla', (tester) async {
    await open(tester);
    await drag(tester, 'e2', 'e5');

    expect(data.globalGraph.nodes, hasLength(1));
  });

  testWidgets('il grafo si mostra e si nasconde', (tester) async {
    await open(tester);
    await tester.tap(find.text('Mostra grafo'));
    await tester.pumpAndSettle();
    expect(find.byType(ChessGraphScreen), findsOneWidget);

    await tester.tap(find.text('Nascondi grafo'));
    await tester.pumpAndSettle();
    expect(find.byType(ChessGraphScreen), findsNothing);
  });

  testWidgets("un'esplorazione creata dal menu compare in lista", (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nuova esplorazione'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Siciliana');
    await tester.tap(find.text('Crea esplorazione'));
    await tester.pumpAndSettle();
    await drag(tester, 'e2', 'e4');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lista esplorazioni'));
    await tester.pumpAndSettle();
    expect(find.text('Siciliana'), findsOneWidget);
  });
}
