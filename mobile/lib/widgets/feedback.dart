import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'ripo.dart';

/// Texte d'erreur (espace réservé si vide), annoncé aux lecteurs d'écran.
class ErrorText extends StatelessWidget {
  /// Crée le texte d'erreur.
  const ErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: message.isEmpty ? const SizedBox(height: 20) : Text(message, style: Txt.error),
  );
}

/// Écran d'attente avec Ripo qui réfléchit.
class LoadingView extends StatelessWidget {
  /// Crée l'écran d'attente.
  const LoadingView({super.key, this.text = 'Chargement…'});

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        const Ripo(size: 90, mood: Mood.think),
        Text(text, style: Txt.body),
      ],
    ),
  );
}
