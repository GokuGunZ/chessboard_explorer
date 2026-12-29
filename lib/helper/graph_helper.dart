import 'package:chess/chess.dart' as ch;
import 'package:flutter_chess_board/flutter_chess_board.dart';
import 'package:hive/hive.dart';
import 'dart:convert';

import 'package:chessboard_explorer/models/chess_graph.dart';
import 'package:chessboard_explorer/models/position_node.dart';
import 'package:chessboard_explorer/models/edge.dart';
import 'package:chessboard_explorer/models/user_graph_data.dart';

/// Aggiorna il grafo con la nuova mossa
String applyMoveToGraph(
  ChessGraph graph,
  String currentNodeId,
  String fenNuova,
) {
  final currentNode = graph.getNode(currentNodeId);
  if (currentNode == null) {
    throw Exception("Nodo corrente non trovato: $currentNodeId");
  }

  final game = ch.Chess.fromFEN(currentNode.fen);

  // trova la mossa effettuata
  final legalMoves = game.generate_moves();
  ch.Move? playedMove;

  for (final m in legalMoves) {
    game.move(m);
    if (game.fen == fenNuova) {
      playedMove = m;
      game.undo();
      break;
    }
    game.undo();
  }

  if (playedMove == null) {
    throw Exception("Mossa non trovata tra quelle legali");
  }

  final newNodeId = fenNuova.hashCode.toString();

  if (!graph.nodes.containsKey(newNodeId)) {
    final newNode = PositionNode(
      id: newNodeId,
      fen: fenNuova,
      depth: currentNode.depth + 1,
    );
    graph.addNode(newNode);
  }

  final edge = Edge(
    fromNodeId: currentNodeId,
    toNodeId: newNodeId,
    moveUci: getUci(playedMove),
    moveSan: getSan(playedMove),
    moveColor: getColor(playedMove.color),
  );

  final updatedCurrent = PositionNode(
    id: currentNode.id,
    fen: currentNode.fen,
    depth: currentNode.depth,
    incomingEdges: currentNode.incomingEdges,
    outgoingEdges: [...currentNode.outgoingEdges, edge],
  );

  final updatedNewNode = PositionNode(
    id: newNodeId,
    fen: fenNuova,
    depth: currentNode.depth + 1,
    incomingEdges: [...graph.nodes[newNodeId]!.incomingEdges, edge],
    outgoingEdges: graph.nodes[newNodeId]!.outgoingEdges,
  );

  graph.nodes[currentNodeId] = updatedCurrent;
  graph.nodes[newNodeId] = updatedNewNode;

  return newNodeId;
}

String getUci(ch.Move move) {
  var uci = "${move.fromAlgebraic}${move.toAlgebraic}";
  if (move.promotion != null) {
    uci += move.promotion!.name[0].toLowerCase();
  }
  return uci;
}

String getColor(Color color) {
  return color == Color.WHITE ? "w" : "b";
}

String getSan(ch.Move move) {
  final pieceLetter = move.piece == ch.PieceType.PAWN
      ? ""
      : move.piece.name[0].toUpperCase();
  final capture = move.captured != null ? "x" : "";
  final to = move.toAlgebraic;
  final promotion = move.promotion != null
      ? "=${move.promotion!.name[0].toUpperCase()}"
      : "";
  return "$pieceLetter$capture$to$promotion";
}

/// Aggiunge a [target] nodi e collegamenti di [source], senza togliere nulla.
/// Modifica [target] sul posto: le schermate che lo mostrano restano allineate.
void mergeGraphInto(ChessGraph target, ChessGraph source) {
  source.nodes.forEach((id, node) {
    final existing = target.nodes[id];
    if (existing == null) {
      target.nodes[id] = node;
      return;
    }
    target.nodes[id] = PositionNode(
      id: existing.id,
      fen: existing.fen,
      depth: existing.depth,
      incomingEdges: [
        ...existing.incomingEdges,
        ...node.incomingEdges.where(
          (e) => !existing.incomingEdges.any(
            (ex) => ex.fromNodeId == e.fromNodeId,
          ),
        ),
      ],
      outgoingEdges: [
        ...existing.outgoingEdges,
        ...node.outgoingEdges.where(
          (e) => !existing.outgoingEdges.any((ex) => ex.toNodeId == e.toNodeId),
        ),
      ],
    );
  });
}

/// Legge il vecchio archivio JSON 'userGraph'. Serve solo a recuperarne i dati:
/// il salvataggio avviene in 'userData' (vedi local_storage_helper.dart).
Future<UserGraphData?> loadGraph() async {
  final box = Hive.box('userGraph');
  final jsonString = box.get('graph');
  if (jsonString == null) {
    return null;
  }
  try {
    final graph = UserGraphData.fromJson(jsonDecode(jsonString));
    print("✅ Grafo caricato con ${graph.globalGraph.nodes.length} nodi");
    return graph;
  } catch (e) {
    print("❌ Errore nel parsing grafo: $e");
    return null;
  }
}
