import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ripo_eleve/api/client.dart';
import 'package:ripo_eleve/api/server_address.dart';

ApiClient clientFor(MockClient m, {String? token}) =>
    ApiClient(baseUrl: 'http://srv/api', client: m, token: token);

void main() {
  test('GET envoie le jeton Bearer et décode le JSON', () async {
    late http.Request seen;
    final api = clientFor(
      MockClient((r) async {
        seen = r;
        return http.Response(jsonEncode({'ok': true}), 200);
      }),
      token: 'abc',
    );
    final data = await api.get('/me');
    expect(data, {'ok': true});
    expect(seen.url.toString(), 'http://srv/api/me');
    expect(seen.method, 'GET');
    expect(seen.headers['Authorization'], 'Bearer abc');
  });

  test('sans jeton, pas d\'en-tête Authorization', () async {
    late http.Request seen;
    final api = clientFor(
      MockClient((r) async {
        seen = r;
        return http.Response('{}', 200);
      }),
    );
    await api.get('/x');
    expect(seen.headers.containsKey('Authorization'), isFalse);
  });

  test('POST envoie un corps JSON', () async {
    late http.Request seen;
    final api = clientFor(
      MockClient((r) async {
        seen = r;
        return http.Response('{}', 200);
      }),
    );
    await api.post('/auth/login', {'email': 'a@b.fr'});
    expect(seen.method, 'POST');
    expect(seen.headers['Content-Type'], contains('application/json'));
    expect(jsonDecode(seen.body), {'email': 'a@b.fr'});
  });

  test('erreur : message du champ "error" et statut', () async {
    final api = clientFor(
      MockClient(
        (_) async => http.Response(
          jsonEncode({'error': 'Mot de passe incorrect.'}),
          401,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    await expectLater(
      api.post('/auth/login', {}),
      throwsA(
        isA<ApiException>()
            .having((e) => e.message, 'message', 'Mot de passe incorrect.')
            .having((e) => e.status, 'status', 401),
      ),
    );
  });

  test('erreur sans JSON : message par défaut', () async {
    final api = clientFor(MockClient((_) async => http.Response('boom', 500)));
    await expectLater(
      api.get('/x'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.message, 'message', 'Une erreur est survenue.')
            .having((e) => e.status, 'status', 500),
      ),
    );
  });

  test('serveur injoignable : statut 0', () async {
    final api = clientFor(MockClient((_) async => throw http.ClientException('down')));
    await expectLater(api.get('/x'), throwsA(isA<ApiException>().having((e) => e.status, 'status', 0)));
  });

  test('normalizeServerUrl', () {
    expect(normalizeServerUrl(' http://192.168.1.20:3000/api/ '), 'http://192.168.1.20:3000/api');
    expect(normalizeServerUrl('ftp://x'), isNull);
    expect(normalizeServerUrl('pas une adresse'), isNull);
    expect(normalizeServerUrl('http://'), isNull);
    expect(normalizeServerUrl('http://user:pw@host/api'), isNull);
    expect(normalizeServerUrl('http://host/api?x=1'), isNull);
    expect(normalizeServerUrl('http://host/api#frag'), isNull);
    expect(normalizeServerUrl('http://host/api?'), isNull);
  });

  test('normalizeServerUrl en release : https seulement', () {
    expect(normalizeServerUrl('http://host/api', release: true), isNull);
    expect(normalizeServerUrl('https://host/api/', release: true), 'https://host/api');
    expect(normalizeServerUrl('http://host/api', release: false), 'http://host/api');
  });

  test('serverLabel : hôte et port', () {
    expect(serverLabel('http://192.168.1.20:3000/api'), '192.168.1.20:3000');
    expect(serverLabel('https://ripo.example/api'), 'ripo.example');
  });

  test('un ? ou # dans le chemin ne détourne pas l\'adresse', () async {
    late http.Request seen;
    final api = clientFor(
      MockClient((r) async {
        seen = r;
        return http.Response('{}', 200);
      }),
    );
    await api.get('/x?a=1#b');
    expect(seen.url.host, 'srv');
    expect(seen.url.path, '/api/x%3Fa=1%23b');
    expect(seen.url.hasQuery, isFalse);
  });
}
