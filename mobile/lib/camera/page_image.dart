import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Côté le plus long autorisé pour une page envoyée (px).
const int maxPageSide = 1600;

/// Qualité JPEG demandée (0-100).
const int jpegQuality = 85;

/// Taille `(largeur, hauteur)` ramenée à 1600 px au plus sur le grand côté.
(int, int) fitWithin(int width, int height, {int max = maxPageSide}) {
  final k = max / (width > height ? width : height);
  if (k >= 1) return (width, height);
  return ((width * k).round(), (height * k).round());
}

/// Poids maximal de la copie envoyée (somme des data URL, en octets).
const int maxPayloadBytes = 25 * 1024 * 1024;

/// Message affiché quand la copie dépasse `maxPayloadBytes`.
const String tooHeavyMessage = 'Ta copie est trop lourde : retire une page.';

/// Décode un JPEG, le ramène à 1600 px au plus, le ré-encode en JPEG 85. Lève si illisible.
Uint8List resizeJpeg(Uint8List bytes) {
  final src = img.decodeImage(bytes);
  if (src == null) throw const FormatException('Image illisible');
  final (w, h) = fitWithin(src.width, src.height);
  final out = (w == src.width && h == src.height)
      ? src
      : img.copyResize(src, width: w, height: h, interpolation: img.Interpolation.average);
  return Uint8List.fromList(img.encodeJpg(out, quality: jpegQuality));
}

/// `resizeJpeg` hors du fil de l'interface (les photos de l'appareil font plusieurs Mo).
Future<Uint8List> resizeJpegOffThread(Uint8List bytes) => compute(resizeJpeg, bytes);

/// Taille totale (octets) des data URL des pages photo.
int payloadSize(Iterable<PageDraft> pages) =>
    pages.fold(0, (sum, p) => sum + (p.isPhoto ? jpegDataUrl(p.jpeg!).length : 0));

/// Encode des octets JPEG en data URL (`data:image/jpeg;base64,...`).
String jpegDataUrl(Uint8List jpeg) => 'data:image/jpeg;base64,${base64Encode(jpeg)}';

/// Une page de la copie : une photo (JPEG) ou un texte saisi à la main.
class PageDraft {
  /// Page photo.
  const PageDraft.photo(Uint8List this.jpeg) : text = null;

  /// Page saisie à la main.
  const PageDraft.typed(String this.text) : jpeg = null;

  final Uint8List? jpeg;
  final String? text;

  /// Vrai pour une page photo.
  bool get isPhoto => jpeg != null;

  /// Copie de la page avec un autre texte (pages saisies).
  PageDraft withText(String t) => PageDraft.typed(t);

  /// Corps JSON attendu par `POST /assignments/{id}/submission`.
  Map<String, String> toJson() => isPhoto ? {'image': jpegDataUrl(jpeg!)} : {'text': text ?? ''};
}

/// Choisit une photo dans la galerie, déjà réduite (1600 px, JPEG 85) ; null si annulé.
Future<Uint8List?> pickFromGallery([ImagePicker? picker]) async {
  final file = await (picker ?? ImagePicker()).pickImage(
    source: ImageSource.gallery,
    maxWidth: maxPageSide.toDouble(),
    maxHeight: maxPageSide.toDouble(),
    imageQuality: jpegQuality,
  );
  return file?.readAsBytes();
}
