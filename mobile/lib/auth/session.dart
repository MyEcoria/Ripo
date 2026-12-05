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
  Future<void> login(String email, String password) =>
      _enter('/auth/login', {'email': email, 'password': password});

  /// Crée un compte élève (rôle `student` uniquement).
  Future<void> register({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
  }) => _enter('/auth/register', {
    'first_name': firstName,
    'last_name': lastName,
    'email': email,
    'password': password,
    'role': 'student',
  });

  Future<void> _enter(String path, Map<String, dynamic> body) async {
    final res = await api.post(path, body) as Map<String, dynamic>;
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
    await _store.clear();
    notifyListeners();
  }
}
