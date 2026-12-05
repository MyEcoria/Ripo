import 'dart:convert';

import 'package:http/http.dart' as http;

/// Adresse de l'API par défaut (émulateur Android → la machine hôte).
const String defaultApiUrl = String.fromEnvironment('RIPO_API', defaultValue: 'http://10.0.2.2:3000/api');

/// Erreur renvoyée par l'API (ou réseau) avec un message prêt à afficher.
class ApiException implements Exception {
  /// Construit l'erreur ; `status` vaut 0 si le serveur est injoignable.
  const ApiException(this.message, this.status);

  final String message;
  final int status;

  @override
  String toString() => message;
}

/// Client JSON de l'API Ripo : adresse, jeton Bearer, erreurs `{"error": ...}`.
class ApiClient {
  /// Crée un client ; `client` est injectable pour les tests.
  ApiClient({String? baseUrl, http.Client? client, this.token})
    : baseUrl = baseUrl ?? defaultApiUrl,
      _http = client ?? http.Client();

  /// Adresse de base, sans « / » final.
  String baseUrl;

  /// Jeton Bearer, ou null si personne n'est connecté.
  String? token;

  final http.Client _http;

  /// GET `path` et renvoie le JSON décodé.
  Future<dynamic> get(String path) => _send('GET', path);

  /// POST `path` avec un corps JSON et renvoie le JSON décodé.
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body ?? <String, dynamic>{});

  /// Adresse complète : `path` est ajouté au chemin de base (un `?` ou `#` y reste du texte).
  Uri _url(String path) {
    final base = Uri.parse(baseUrl);
    final tail = path.startsWith('/') ? path : '/$path';
    return base.replace(path: '${base.path}$tail');
  }

  Future<dynamic> _send(String method, String path, [Object? body]) async {
    final request = http.Request(method, _url(path));
    final t = token;
    if (t != null) request.headers['Authorization'] = 'Bearer $t';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(request));
    } catch (_) {
      throw const ApiException('Impossible de joindre le serveur. Vérifie ta connexion.', 0);
    }
    final data = _decode(res.bodyBytes);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final msg = data is Map ? data['error'] : null;
      throw ApiException(msg is String ? msg : 'Une erreur est survenue.', res.statusCode);
    }
    return data;
  }

  /// Décode le JSON ; renvoie une map vide si le corps est vide ou invalide.
  dynamic _decode(List<int> bytes) {
    try {
      return jsonDecode(utf8.decode(bytes));
    } catch (_) {
      return <String, dynamic>{};
    }
  }
}
