import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:ripo_eleve/camera/page_image.dart';
import 'package:ripo_eleve/screens/inscription_screen.dart';
import 'package:ripo_eleve/screens/photo_parts.dart';

void main() {
  test('fitWithin réduit le grand côté à 1600 px', () {
    expect(fitWithin(4000, 3000), (1600, 1200));
    expect(fitWithin(3000, 4000), (1200, 1600));
  });

  test('fitWithin ne grossit jamais une petite image', () {
    expect(fitWithin(800, 600), (800, 600));
    expect(fitWithin(1600, 1600), (1600, 1600));
  });

  test('resizeJpeg ramène une grande photo à 1600 px en JPEG', () {
    final big = Uint8List.fromList(img.encodeJpg(img.Image(width: 2400, height: 1200), quality: 90));
    final out = img.decodeJpg(resizeJpeg(big))!;
    expect((out.width, out.height), (1600, 800));
  });

  test('resizeJpeg garde une petite photo à sa taille et refuse un fichier illisible', () {
    final small = Uint8List.fromList(img.encodeJpg(img.Image(width: 300, height: 200)));
    final out = img.decodeJpg(resizeJpeg(small))!;
    expect((out.width, out.height), (300, 200));
    expect(() => resizeJpeg(Uint8List.fromList([1, 2, 3])), throwsFormatException);
  });

  test('payloadSize additionne les data URL des photos seulement', () {
    final photo = PageDraft.photo(Uint8List(30));
    expect(payloadSize([photo, const PageDraft.typed('abc')]), jpegDataUrl(Uint8List(30)).length);
    expect(payloadSize([photo, photo]), 2 * jpegDataUrl(Uint8List(30)).length);
    expect(maxPayloadBytes, 25 * 1024 * 1024);
  });

  test('jpegDataUrl a le bon préfixe et un base64 valide', () {
    final bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
    final url = jpegDataUrl(bytes);
    expect(url, startsWith('data:image/jpeg;base64,'));
    expect(base64Decode(url.split(',').last), bytes);
  });

  test('PageDraft.toJson : photo ou texte', () {
    expect(
      PageDraft.photo(Uint8List.fromList([1, 2])).toJson()['image'],
      startsWith('data:image/jpeg;base64,'),
    );
    expect(const PageDraft.typed('Bonjour').toJson(), {'text': 'Bonjour'});
  });

  test('libellés de la page Photos', () {
    expect(sendLabel(0, false), 'Aucune page pour l’instant');
    expect(sendLabel(1, false), 'Envoyer ma copie (1 page)');
    expect(sendLabel(3, false), 'Envoyer ma copie (3 pages)');
    expect(photoHint(8, true), '8 pages au maximum');
    expect(photoHint(1, true), 'Cadre la page 2 et touche le bouton');
  });

  test('checkSignup renvoie la première erreur', () {
    String check({String f = 'Léa', String l = 'M', String e = 'a@b.fr', String p = '12345678'}) =>
        checkSignup(first: f, last: l, email: e, password: p);
    expect(check(), '');
    expect(check(f: ' '), 'Écris ton prénom.');
    expect(check(e: 'nope'), 'Écris une adresse email valide.');
    expect(check(p: '1234'), 'Le mot de passe doit avoir au moins 8 caractères.');
  });
}
