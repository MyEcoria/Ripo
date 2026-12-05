import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ripo_eleve/api/client.dart';
import 'package:ripo_eleve/auth/session.dart';

class MemoryStore implements SessionStore {
  String? token;
  String? user;

  @override
  Future<String?> readToken() async => token;
  @override
  Future<String?> readUser() async => user;
  @override
  Future<void> save(String t, String u) async {
    token = t;
    user = u;
  }

  @override
  Future<void> saveUser(String u) async => user = u;
  @override
  Future<void> clear() async {
    token = null;
    user = null;
  }
}

Map<String, dynamic> userJson(String role) => {
  'id': 'u1',
  'name': 'Léa Martin',
  'email': 'l@x.fr',
  'role': role,
  'xp': 0,
  'level': 1,
  'xp_in_level': 0,
  'xp_per_level': 100,
  'streak': 0,
  'badges': <String>[],
};

http.Response ok(Object body) =>
    http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});

Session build(MockClient m, MemoryStore store) => Session(
  api: ApiClient(baseUrl: 'http://s/api', client: m),
  store: store,
);

void main() {
  test('login élève : jeton posé, profil et stockage remplis', () async {
    final store = MemoryStore();
    final s = build(MockClient((_) async => ok({'token': 't1', 'user': userJson('student')})), store);
    await s.login('l@x.fr', 'secret123');
    expect(s.user?.name, 'Léa Martin');
    expect(s.api.token, 't1');
    expect(store.token, 't1');
  });

  test('login professeur : refusé, aucune session', () async {
    final store = MemoryStore();
    final s = build(MockClient((_) async => ok({'token': 't1', 'user': userJson('teacher')})), store);
    await expectLater(
      s.login('p@x.fr', 'secret123'),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', teacherRefusal)),
    );
    expect(s.user, isNull);
    expect(s.api.token, isNull);
    expect(store.token, isNull);
  });

  test('register envoie le rôle student', () async {
    late Map body;
    final s = build(
      MockClient((r) async {
        body = jsonDecode(r.body) as Map;
        return ok({'token': 't', 'user': userJson('student')});
      }),
      MemoryStore(),
    );
    await s.register(firstName: 'Léa', lastName: 'Martin', email: 'l@x.fr', password: 'secret123');
    expect(body['role'], 'student');
    expect(body['first_name'], 'Léa');
  });

  test('restore recharge le jeton et le profil en cache', () async {
    final store = MemoryStore()
      ..token = 'old'
      ..user = jsonEncode(userJson('student'));
    final s = build(MockClient((_) async => http.Response('{}', 200)), store);
    await s.restore();
    expect(s.user?.id, 'u1');
    expect(s.api.token, 'old');
  });

  test('refresh : une erreur réseau garde la session', () async {
    final store = MemoryStore()
      ..token = 'old'
      ..user = jsonEncode(userJson('student'));
    final s = build(MockClient((_) async => http.Response('{}', 503)), store);
    await s.restore();
    await s.refresh();
    expect(s.user, isNotNull);
    expect(store.token, 'old');
  });

  test('refresh : un 401 ferme la session', () async {
    final store = MemoryStore()
      ..token = 'old'
      ..user = jsonEncode(userJson('student'));
    final s = build(MockClient((_) async => http.Response(jsonEncode({'error': 'x'}), 401)), store);
    await s.restore();
    await s.refresh();
    expect(s.user, isNull);
    expect(s.api.token, isNull);
    expect(store.token, isNull);
  });

  test('logout efface tout', () async {
    final store = MemoryStore()
      ..token = 'old'
      ..user = jsonEncode(userJson('student'));
    final s = build(MockClient((_) async => http.Response('{}', 200)), store);
    await s.restore();
    await s.logout();
    expect(s.user, isNull);
    expect(store.user, isNull);
  });
}
