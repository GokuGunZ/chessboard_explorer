import 'package:chessboard_explorer/models/edge.dart';
import 'package:chessboard_explorer/models/exploration.dart';
import 'package:chessboard_explorer/models/exploration_statistics.dart';
import 'package:chessboard_explorer/models/user_data.dart';
import 'package:flutter/material.dart';
import 'screens/chess_board_screen.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:chessboard_explorer/models/user_graph_data.dart';
import 'helper/local_storage_helper.dart';
import 'package:chessboard_explorer/models/chess_graph.dart';
import 'package:chessboard_explorer/models/position_node.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // inizializza Hive
  await Hive.initFlutter();
  Hive.registerAdapter(EdgeAdapter());
  Hive.registerAdapter(PositionNodeAdapter());
  Hive.registerAdapter(ChessGraphAdapter());
  Hive.registerAdapter(ExplorationAdapter());
  Hive.registerAdapter(UserGraphDataAdapter());
  Hive.registerAdapter(UserDataAdapter());
  Hive.registerAdapter(ExplorationStatisticsAdapter());
  await Hive.openBox('userGraph');

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chessboard Explorer',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      home: FutureBuilder<UserGraphData>(
        future: loadUserGraphData(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          // Non proseguire con un grafo vuoto: sovrascriverebbe i dati salvati
          if (snapshot.hasError) {
            debugPrint("Errore nel caricamento dei dati: ${snapshot.error}");
            return const Scaffold(
              body: Center(child: Text("Impossibile caricare i dati salvati")),
            );
          }

          return ChessBoardScreen(
            userGraphData: snapshot.data!,
            graph: snapshot.data!.globalGraph,
          );
        },
      ),
    );
  }
}
