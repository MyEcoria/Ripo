import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'feedback.dart';
import 'neo_card.dart';
import 'top_bar.dart';

/// Pastille jaune (« + 50 XP à gagner »).
class Pill extends StatelessWidget {
  /// Crée une pastille.
  const Pill(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
    decoration: BoxDecoration(
      color: Palette.yellow,
      borderRadius: BorderRadius.circular(99),
      border: Border.fromBorderSide(neoBorder),
    ),
    child: Text(text, style: Txt.small.copyWith(fontWeight: FontWeight.w700)),
  );
}

/// Chronomètre affiché en haut d'une manche (« 0:42 », « 7 s »).
class TimerChip extends StatelessWidget {
  /// Crée le chrono avec son texte.
  const TimerChip(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: Txt.heading.copyWith(color: Palette.violet));
}

/// Barre de temps restant : `value` entre 0 et 1.
class TimeBar extends StatelessWidget {
  /// Crée la barre.
  const TimeBar(this.value, {super.key});

  final double value;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(99),
    child: LinearProgressIndicator(
      value: value.clamp(0.0, 1.0),
      minHeight: 10,
      backgroundColor: Palette.lavender,
      color: Palette.violet,
    ),
  );
}

/// Bandeau d'avertissement des capteurs (rien si le texte est vide).
class PresenceBanner extends StatelessWidget {
  /// Crée le bandeau pour `warning`.
  const PresenceBanner(this.warning, {super.key});

  final ValueListenable<String> warning;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: warning,
    builder: (_, text, _) => text.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              liveRegion: true,
              child: NeoCard(
                color: Palette.pink,
                radius: 14,
                padding: const EdgeInsets.all(12),
                child: Text(text, style: Txt.body),
              ),
            ),
          ),
  );
}

/// Page d'un jeu : barre du haut, contenu défilant, marges communes.
class GamePage extends StatelessWidget {
  /// Crée une page ; `title` vide masque le titre, `trailing` va à droite de la barre.
  const GamePage({super.key, required this.child, this.title = '', this.trailing, this.light = false});

  final Widget child;
  final String title;
  final Widget? trailing;

  /// Fond violet (coffre) : titre et retour en blanc.
  final bool light;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: light ? Palette.violet : null,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TopBar(title: title, light: light),
                    ),
                    ?trailing,
                  ],
                ),
                Expanded(
                  child: Padding(padding: const EdgeInsets.only(left: 8), child: child),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Page d'attente ou d'erreur d'un jeu.
class GameLoading extends StatelessWidget {
  /// Crée la page ; un message d'erreur remplace l'attente.
  const GameLoading({super.key, this.error = '', this.text = 'Chargement…'});

  final String error;
  final String text;

  @override
  Widget build(BuildContext context) =>
      GamePage(child: error.isEmpty ? LoadingView(text: text) : ErrorText(error));
}
