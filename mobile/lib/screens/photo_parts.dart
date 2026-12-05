import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Nombre maximum de pages d'une copie.
const maxPages = 8;

/// Consigne sous le bouton, selon l'état de la caméra et le nombre de pages.
String photoHint(int count, bool live) {
  if (count >= maxPages) return '8 pages au maximum';
  if (!live) {
    return count == 0
        ? 'Touche le bouton pour choisir la photo de la page 1'
        : 'Touche à nouveau pour ajouter une page';
  }
  return 'Cadre la page ${count + 1} et touche le bouton';
}

/// Libellé du bouton d'envoi.
String sendLabel(int count, bool sending) {
  if (sending) return 'Lecture de ta copie…';
  if (count == 0) return 'Aucune page pour l’instant';
  return 'Envoyer ma copie ($count page${count > 1 ? 's' : ''})';
}

/// Bouton rond de prise de vue.
class Shutter extends StatelessWidget {
  /// Crée le déclencheur ; `onPressed` null le désactive.
  const Shutter({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    enabled: onPressed != null,
    child: GestureDetector(
      onTap: onPressed,
      child: Opacity(
        opacity: onPressed == null ? 0.5 : 1,
        child: Container(
          width: 72,
          height: 72,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: Palette.yellow, width: 4),
          ),
          child: const DecoratedBox(
            decoration: BoxDecoration(shape: BoxShape.circle, color: Palette.yellow),
          ),
        ),
      ),
    ),
  );
}

/// Pastille numérotée (ou « + » pour la caméra) de la bande de pages.
class PageThumb extends StatelessWidget {
  /// Crée une pastille.
  const PageThumb({
    super.key,
    required this.text,
    required this.label,
    required this.on,
    required this.onTap,
    this.fresh = false,
  });

  final String text;
  final String label;
  final bool on;
  final bool fresh;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedScale(
        scale: fresh ? 1.2 : 1,
        duration: const Duration(milliseconds: 200),
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? Palette.yellow : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.fromBorderSide(neoBorder),
          ),
          child: ExcludeSemantics(child: Text(text, style: Txt.body)),
        ),
      ),
    ),
  );
}

/// Flash blanc qui s'estompe, posé sur l'aperçu à chaque capture.
class Flash extends StatelessWidget {
  /// Crée le flash ; il rejoue à chaque nouvelle `Key`.
  const Flash({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.9, end: 0),
      duration: const Duration(milliseconds: 350),
      builder: (_, v, _) => ColoredBox(color: Colors.white.withValues(alpha: v)),
    ),
  );
}
