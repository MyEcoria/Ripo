import 'package:speech_to_text/speech_to_text.dart';

/// Dictée vocale (réponse à l'oral du duel), remplaçable dans les tests.
abstract class Dictation {
  /// Prépare la dictée (demande les permissions micro et reconnaissance). Faux si indisponible.
  Future<bool> prepare({void Function()? onEnd});

  /// Commence à écouter en français. `onWords` reçoit chaque morceau reconnu,
  /// `onEnd` est appelé quand l'écoute s'arrête. Renvoie faux si la dictée est indisponible.
  Future<bool> start({required void Function(String words) onWords, required void Function() onEnd});

  /// Arrête l'écoute en cours.
  Future<void> stop();
}

/// Dictée du téléphone (reconnaissance vocale du système, fr-FR).
class DeviceDictation implements Dictation {
  final SpeechToText _speech = SpeechToText();

  void Function()? _onEnd;
  Future<bool>? _ready;

  @override
  Future<bool> prepare({void Function()? onEnd}) {
    if (onEnd != null) _onEnd = onEnd;
    return _ready ??= _init();
  }

  Future<bool> _init() async {
    try {
      return await _speech.initialize(
        onStatus: (status) {
          if (status == SpeechToText.doneStatus || status == SpeechToText.notListeningStatus) _onEnd?.call();
        },
        onError: (_) => _onEnd?.call(),
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> start({required void Function(String words) onWords, required void Function() onEnd}) async {
    if (!await prepare(onEnd: onEnd)) return false;
    await _speech.listen(
      listenOptions: SpeechListenOptions(partialResults: false, localeId: 'fr_FR'),
      onResult: (r) {
        if (r.finalResult) onWords(r.recognizedWords);
      },
    );
    return true;
  }

  @override
  Future<void> stop() => _speech.stop();
}
