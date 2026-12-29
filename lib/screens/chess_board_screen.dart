import 'package:chessboard_explorer/models/user_graph_data.dart';
import 'package:chessboard_explorer/widgets/main_drawer.dart';
import 'package:flutter/material.dart';
import 'dart:ui' as UI;
import 'package:flutter_chess_board/flutter_chess_board.dart';

import 'package:chessboard_explorer/models/chess_graph.dart';
import 'package:chessboard_explorer/models/position_node.dart';
import 'package:chessboard_explorer/screens/chess_graph_screen.dart';
import 'package:chessboard_explorer/helper/graph_helper.dart';
import 'package:chessboard_explorer/helper/local_storage_helper.dart';

class ChessBoardScreen extends StatefulWidget {
  final ChessGraph graph;
  final UserGraphData userGraphData;

  const ChessBoardScreen({
    super.key,
    required this.userGraphData,
    required this.graph,
  });

  @override
  State<ChessBoardScreen> createState() => _ChessBoardScreenState();
}

class _ChessBoardScreenState extends State<ChessBoardScreen>
    with SingleTickerProviderStateMixin {
  bool showGraph = false;
  late AnimationController _controller;
  late Animation<double> _boardHeightFactor;
  late ChessBoardController chessboardController;
  late PositionNode currentNode;
  final GlobalKey<ChessGraphScreenState> graphKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    chessboardController = ChessBoardController();
    // Nodo root come punto di partenza
    currentNode = widget.graph.getNode(
      widget.graph.lastVisitedNodeId ?? widget.graph.rootNodeId,
    )!;
    chessboardController.loadFen(currentNode.fen);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _boardHeightFactor = Tween<double>(
      begin: 1.0,
      end: 0.4,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  void _onMove() async {
    final newFen = chessboardController.getFen();
    try {
      final newNodeId = applyMoveToGraph(widget.graph, currentNode.id, newFen);

      setState(() {
        currentNode = widget.graph.getNode(newNodeId)!;
      });

      widget.graph.updateLastPosition(newNodeId);
      // 🔥 ricostruisce il grafo con il nuovo selectedNodeId
      graphKey.currentState?.updateSelectedNode(currentNode.id);
      graphKey.currentState?.rebuildGraph();

      // widget.graph è il grafo globale di userGraphData
      await saveUserGraphData(widget.userGraphData);
    } catch (e) {
      debugPrint("Errore applyMoveToGraph: $e");
    }
  }

  void toggleGraph() {
    setState(() {
      showGraph = !showGraph;
      if (showGraph) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  void _onNodeTap(PositionNode tappedNode) {
    chessboardController.loadFen(tappedNode.fen);
    setState(() {
      currentNode = tappedNode;
    });

    // 🔥 aggiorna la vista grafo
    graphKey.currentState?.updateSelectedNode(currentNode.id);
    graphKey.currentState?.rebuildGraph();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: AlignmentGeometry.xy(0, -0.5),
          colors: [Colors.blueGrey, UI.Color.fromARGB(230, 43, 43, 43)],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        drawer: MainDrawer(userGraphData: widget.userGraphData),
        appBar: AppBar(
          title: const Text(
            "Chess Explorer",
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: Colors.transparent,
        ),
        body: Column(
          children: [
            Expanded(
              flex: 2,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (_, __) => SizedBox(
                  height:
                      MediaQuery.of(context).size.height *
                      _boardHeightFactor.value,
                  child: ChessBoard(
                    controller: chessboardController,
                    enableUserMoves: true,
                    onMove: _onMove,
                  ),
                ),
              ),
            ),
            if (showGraph)
              Expanded(
                flex: 3,
                child: ChessGraphScreen(
                  key: graphKey,
                  graph: widget.graph,
                  onNodeTap: _onNodeTap,
                  selectedNodeId: currentNode.id,
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: ElevatedButton(
                onPressed: toggleGraph,
                child: Text(showGraph ? 'Nascondi grafo' : 'Mostra grafo'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
