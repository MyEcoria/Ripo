import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/server_address.dart';
import '../app_scope.dart';
import '../widgets/neo_button.dart';

/// Boîte « Serveur » : saisir une autre adresse d'API (ex. http://192.168.1.20:3000/api).
Future<void> showServerDialog(BuildContext context) {
  final api = SessionScope.of(context).api;
  return showDialog<void>(
    context: context,
    builder: (_) => _ServerDialog(api: api),
  );
}

class _ServerDialog extends StatefulWidget {
  const _ServerDialog({required this.api});

  final ApiClient api;

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  late final _ctrl = TextEditingController(text: widget.api.baseUrl);
  String _error = '';

  String get _hint => kReleaseMode
      ? 'Adresse invalide : commence par https:// (sans identifiant, ? ni #).'
      : 'Adresse invalide : commence par http:// ou https:// (sans identifiant, ? ni #).';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final url = normalizeServerUrl(_ctrl.text);
    if (url == null) return setState(() => _error = _hint);
    widget.api.baseUrl = url;
    await saveServerUrl(url);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _reset() async {
    widget.api.baseUrl = defaultApiUrl;
    await saveServerUrl(null);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Serveur'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        TextField(
          controller: _ctrl,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            hintText: kReleaseMode ? 'https://serveur.exemple.fr/api' : 'http://192.168.1.20:3000/api',
          ),
        ),
        if (_error.isNotEmpty) Text(_error),
      ],
    ),
    actions: [
      LinkButton('Adresse par défaut', onPressed: _reset),
      NeoButton(label: 'Enregistrer', onPressed: _save, color: const Color(0xFFFFD23F)),
    ],
  );
}
