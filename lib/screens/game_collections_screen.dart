import 'package:chessboard_explorer/helper/chess_com_importer.dart';
import 'package:chessboard_explorer/helper/game_collection_storage.dart';
import 'package:chessboard_explorer/helper/position_index.dart';
import 'package:chessboard_explorer/models/imported_game.dart';
import 'package:chessboard_explorer/screens/collection_analysis_screen.dart';
import 'package:chessboard_explorer/widgets/result_bar.dart';
import 'package:flutter/material.dart';

/// Elenco delle raccolte importate: contro una persona o di un giocatore.
class GameCollectionsScreen extends StatefulWidget {
  final ChessComImporter? importer;

  const GameCollectionsScreen({super.key, this.importer});

  @override
  State<GameCollectionsScreen> createState() => _GameCollectionsScreenState();
}

class _GameCollectionsScreenState extends State<GameCollectionsScreen> {
  late final _importer = widget.importer ?? ChessComImporter();
  List<GameCollection>? _collections;

  // Importazione in corso, una alla volta
  GameCollection? _running;
  int _done = 0;
  int _total = 0;
  bool _stop = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    if (widget.importer == null) _importer.client.close();
    super.dispose();
  }

  Future<void> _reload() async {
    final collections = await loadGameCollections();
    if (mounted) setState(() => _collections = collections);
  }

  Future<void> _sync(GameCollection start) async {
    setState(() {
      _running = start;
      _done = _total = 0;
      _stop = false;
    });
    var latest = start;
    String? message;
    try {
      latest = await _importer.sync(
        start,
        onMonth: (partial, month, games, done, total) async {
          await saveMonth(partial, month, games);
          latest = partial;
          if (!mounted) return false;
          setState(() {
            _running = partial;
            _done = done;
            _total = total;
          });
          return !_stop;
        },
      );
      final added = latest.total - start.total;
      message = _stop
          ? 'Importazione interrotta: partite nuove $added'
          : latest.total == 0
          ? start.isSinglePlayer
                ? 'Nessuna partita trovata nel periodo scelto'
                : 'Nessuna partita trovata contro ${start.opponent}: '
                      'controlla i due nomi'
          : 'Partite nuove: $added';
    } on ImportException catch (e) {
      message = e.message;
    } catch (e) {
      debugPrint("Errore nell'importazione: $e");
      message = 'Importazione non riuscita: dati inattesi da Chess.com';
    }

    // Le raccolte vuote non servono: di solito il nome è sbagliato
    if (latest.total == 0) {
      await deleteGameCollection(latest);
    } else {
      await saveGameCollection(latest);
    }
    if (!mounted) return;
    setState(() => _running = null);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
    await _reload();
  }

  Future<void> _askImport() async {
    final request = await showDialog<GameCollection>(
      context: context,
      builder: (_) => _ImportDialog(
        username:
            _collections
                ?.where((c) => !c.isSinglePlayer)
                .firstOrNull
                ?.username ??
            '',
        monthsAgo: _importer.monthsAgo,
      ),
    );
    if (request == null) return;
    // Se la raccolta esiste già la si aggiorna
    final existing = await loadGameCollection(request.id);
    await _sync(existing?.extendedTo(request.fromMonth) ?? request);
  }

  Future<void> _askDelete(GameCollection collection) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminare la raccolta?'),
        content: Text(
          '${collection.title}, ${collection.total} in tutto. '
          'Potrai importarle di nuovo da Chess.com.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await deleteGameCollection(collection);
    await _reload();
  }

  Widget _progress(GameCollection running) => Card(
    margin: const EdgeInsets.all(12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Importo: ${running.title}'),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: _total == 0 ? null : _done / _total),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  _total == 0
                      ? 'Contatto Chess.com'
                      : 'Mesi letti $_done di $_total, '
                            'partite ${running.total}',
                ),
              ),
              TextButton(
                onPressed: _stop ? null : () => setState(() => _stop = true),
                child: const Text('Interrompi'),
              ),
            ],
          ),
          const Text(
            "Se esci da questa schermata l'importazione si ferma; "
            'riprenderà da qui con Aggiorna.',
            style: TextStyle(fontSize: 12),
          ),
        ],
      ),
    ),
  );

  Widget _tile(GameCollection collection) {
    final results = ResultCount(
      collection.wins,
      collection.draws,
      collection.losses,
    );
    final from = collection.fromMonth?.split('/').reversed.join('/');
    final synced = collection.syncedAt;
    return ListTile(
      title: Text(collection.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${results.total} partite${from == null ? '' : ' dal $from'}, '
            '${synced == null ? 'importazione incompleta' : 'aggiornate il ${formatDate(synced)}'}',
          ),
          const SizedBox(height: 6),
          ResultBar(results: results),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Aggiorna',
            icon: const Icon(Icons.refresh),
            onPressed: _running == null ? () => _sync(collection) : null,
          ),
          IconButton(
            tooltip: 'Elimina',
            icon: const Icon(Icons.delete_outline),
            onPressed: _running == null ? () => _askDelete(collection) : null,
          ),
        ],
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CollectionAnalysisScreen(collection: collection),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final collections = _collections;
    final running = _running;
    return Scaffold(
      appBar: AppBar(title: const Text('Partite importate')),
      floatingActionButton: collections == null || running != null
          ? null
          : FloatingActionButton.extended(
              onPressed: _askImport,
              icon: const Icon(Icons.download),
              label: const Text('Importa'),
            ),
      body: collections == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                if (running != null) _progress(running),
                if (collections.isEmpty && running == null)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Importa da Chess.com le tue partite contro una persona, '
                      'o tutte quelle di un giocatore, per studiare aperture e '
                      'risultati.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ...collections.map(_tile),
              ],
            ),
    );
  }
}

class _ImportDialog extends StatefulWidget {
  final String username;
  final String Function(int months) monthsAgo;

  const _ImportDialog({required this.username, required this.monthsAgo});

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  final _form = GlobalKey<FormState>();
  late final _username = TextEditingController(text: widget.username);
  final _opponent = TextEditingController();
  final _player = TextEditingController();
  bool _single = false;
  int _months = 12; // 0: tutte

  @override
  void dispose() {
    _username.dispose();
    _opponent.dispose();
    _player.dispose();
    super.dispose();
  }

  String? _validate(String? value) =>
      ChessComImporter.isValidUsername((value ?? '').trim())
      ? null
      : 'Solo lettere, numeri, - e _';

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.of(context).pop(
      _single
          ? GameCollection(
              username: _player.text.trim(),
              fromMonth: _months == 0 ? null : widget.monthsAgo(_months),
            )
          : GameCollection(
              username: _username.text.trim(),
              opponent: _opponent.text.trim(),
            ),
    );
  }

  Widget _nameField(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
    bool last = true,
  }) => TextFormField(
    key: ValueKey(label),
    controller: controller,
    autocorrect: false,
    decoration: InputDecoration(labelText: label),
    validator: validator ?? _validate,
    textInputAction: last ? TextInputAction.done : TextInputAction.next,
    onFieldSubmitted: last ? (_) => _submit() : null,
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Importa da Chess.com'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RadioGroup<bool>(
            groupValue: _single,
            onChanged: (value) => setState(() => _single = value!),
            child: const Column(
              children: [
                RadioListTile(
                  value: false,
                  contentPadding: EdgeInsets.zero,
                  title: Text('Le mie partite contro una persona'),
                ),
                RadioListTile(
                  value: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('Tutte le partite di un giocatore'),
                ),
              ],
            ),
          ),
          if (_single) ...[
            _nameField(_player, 'Nome utente del giocatore'),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _months,
              decoration: const InputDecoration(labelText: 'Periodo'),
              items: const [
                DropdownMenuItem(value: 3, child: Text('Ultimi 3 mesi')),
                DropdownMenuItem(value: 12, child: Text('Ultimi 12 mesi')),
                DropdownMenuItem(value: 0, child: Text('Tutte')),
              ],
              onChanged: (value) => _months = value!,
            ),
          ] else ...[
            _nameField(_username, 'Il tuo nome utente', last: false),
            _nameField(
              _opponent,
              "Nome utente dell'avversario",
              validator: (value) =>
                  _validate(value) ??
                  (value!.trim().toLowerCase() ==
                          _username.text.trim().toLowerCase()
                      ? 'I due nomi sono uguali'
                      : null),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annulla'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Importa')),
    ],
  );
}
