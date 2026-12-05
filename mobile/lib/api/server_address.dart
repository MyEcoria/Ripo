import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'client.dart';

const _key = 'ripo_api_url';

/// Valide et nettoie une adresse saisie ; renvoie null si elle est invalide.
///
/// Refuse les identifiants, `?` et `#`. En version release (`release`), seul https est accepté.
String? normalizeServerUrl(String input, {bool release = kReleaseMode}) {
  final text = input.trim().replaceAll(RegExp(r'/+$'), '');
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) return null;
  final schemeOk = uri.scheme == 'https' || (!release && uri.scheme == 'http');
  final clean = uri.userInfo.isEmpty && !uri.hasQuery && !uri.hasFragment && !text.contains(RegExp('[?#]'));
  return schemeOk && clean ? text : null;
}

/// Partie à afficher pour reconnaître le serveur : `hôte:port`.
String serverLabel(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return url;
  return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
}

/// Adresse enregistrée, ou l'adresse par défaut.
Future<String> loadServerUrl() async {
  final prefs = await SharedPreferences.getInstance();
  final saved = prefs.getString(_key);
  return (saved == null ? null : normalizeServerUrl(saved)) ?? defaultApiUrl;
}

/// Enregistre l'adresse du serveur (vide = revenir à l'adresse par défaut).
Future<void> saveServerUrl(String? url) async {
  final prefs = await SharedPreferences.getInstance();
  if (url == null) {
    await prefs.remove(_key);
  } else {
    await prefs.setString(_key, url);
  }
}
