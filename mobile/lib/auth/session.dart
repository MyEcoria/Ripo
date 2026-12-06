import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/client.dart';
import '../api/models.dart';

/// Stockage du jeton et du profil en cache (injectable pour les tests).
abstract class SessionStore {
  /// Lit le jeton.
  Future<String?> readToken();

  /// Lit le profil en cache (JSON).
  Future<String?> readUser();

  /// Enregistre jeton et profil.
  Future<void> save(String token, String userJson);

  /// Met à jour le profil seul.
  Future<void> saveUser(String userJson);

  /// Efface tout.
  Future<void> clear();
}

/// Jeton dans le stockage sécurisé, profil dans les préférences.
class DeviceSessionStore implements SessionStore {
  static const _tokenKey = 'ripo_token';
  static const _userKey = 'ripo_user';
  final _secure = const FlutterSecureStorage();

  @override
  Future<String?> readToken() => _secure.read(key: _tokenKey);

  @override
  Future<String?> readUser() async => (await SharedPreferences.getInstance()).getString(_userKey);

  @override
  Future<void> save(String token, String userJson) async {
    await _secure.write(key: _tokenKey, value: token);
    await saveUser(userJson);
  }

  @override
  Future<void> saveUser(String userJson) async =>
      (await SharedPreferences.getInstance()).setString(_userKey, userJson);

  @override
  Future<void> clear() async {
    await _secure.delete(key: _tokenKey);
    await (await SharedPreferences.getInstance()).remove(_userKey);
  }
}

/// Message affiché si un professeur essaie de se connecter dans l'app.
const teacherRefusal = 'Cette app est réservée aux élèves. Les professeurs utilisent le site web.';

/// Session de l'élève : jeton, profil en cache, connexion, inscription, déconnexion.
class Session extends ChangeNotifier {
  /// Crée la session autour d'un client API et d'un stockage.
  Session({required this.api, required this._store});

  /// Client API partagé (le jeton y est posé par la session).
  final ApiClient api;
  final SessionStore _store;

  User? _user;
  ({String email, String token})? _pending;

  /// Lien de confirmation vérifié, en attente de connexion (jamais enregistré).
  ({String email, String token})? get pendingConfirmation => _pending;

  /// Élève connecté, ou null.
  User? get user => _user;

  /// Recharge le jeton et le profil du dernier lancement.
  Future<void> restore() async {
    final token = await _store.readToken();
    final raw = await _store.readUser();
    if (token == null || raw == null) return;
    try {
      _user = User.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      api.token = token;
    } catch (_) {
      await _store.clear();
    }
    notifyListeners();
  }

  /// Connecte un élève ; refuse les comptes professeur.
  /// Si l'adresse est celle d'un lien de confirmation en attente, le jeton l'accompagne.
  Future<void> login(String email, String password) async {
    final pending = _pending;
    final body = <String, dynamic>{'email': email, 'password': password};
    if (pending != null && pending.email == email.trim().toLowerCase()) {
      body['confirm_token'] = pending.token;
    }
    await _enter('/auth/login', body);
    _pending = null;
  }

  /// Retient (en mémoire seulement) un lien vérifié : il active le compte à la prochaine connexion.
  void setPendingConfirmation(String email, String token) {
    _pending = (email: email.trim().toLowerCase(), token: token);
    notifyListeners();
  }

  /// Crée un compte élève (rôle `student` uniquement). Renvoie l'adresse à confirmer
  /// si le serveur attend la confirmation par email (pas de connexion), sinon null (connecté).
  Future<String?> register({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
  }) async {
    final res = await api.post('/auth/register', {
      'first_name': firstName,
      'last_name': lastName,
      'email': email,
      'password': password,
      'role': 'student',
    }) as Map<String, dynamic>;
    if (res['pending'] == true) return (res['email'] as String?) ?? email;
    await _enterWith(res);
    return null;
  }

  /// Demande un nouvel email de confirmation (le serveur répond toujours « ok »).
  Future<void> resendConfirmation(String email) async {
    await api.post('/auth/resend', {'email': email});
  }

  /// Vérifie le lien reçu par email (n'active rien) ; renvoie l'adresse et le rôle du compte.
  Future<({String email, String role})> confirmEmail(String token) async {
    final res = await api.post('/auth/confirm', {'token': token}) as Map<String, dynamic>;
    return (email: res['email'] as String? ?? '', role: res['role'] as String? ?? 'student');
  }

  Future<void> _enter(String path, Map<String, dynamic> body) async {
    await _enterWith(await api.post(path, body) as Map<String, dynamic>);
  }

  Future<void> _enterWith(Map<String, dynamic> res) async {
    final user = User.fromJson(res['user'] as Map<String, dynamic>);
    if (user.isTeacher) throw const ApiException(teacherRefusal, 403);
    api.token = res['token'] as String;
    await _store.save(api.token!, jsonEncode(user.toJson()));
    _user = user;
    notifyListeners();
  }

  /// Met le profil à jour ; ne déconnecte que si le serveur répond 401.
  Future<void> refresh() async {
    try {
      final res = await api.get('/me') as Map<String, dynamic>;
      _user = User.fromJson(res);
      await _store.saveUser(jsonEncode(_user!.toJson()));
      notifyListeners();
    } on ApiException catch (e) {
      if (e.status == 401) await logout();
    }
  }

  /// À appeler sur toute erreur d'API : ferme la session si c'est un 401.
  Future<void> handleError(Object error) async {
    if (error is ApiException && error.status == 401) await logout();
  }

  /// Ferme la session et efface le jeton.
  Future<void> logout() async {
    api.token = null;
    _user = null;
    _pending = null;
    await _store.clear();
    notifyListeners();
  }
}
