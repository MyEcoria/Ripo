import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Bouton « néo-brutal » : bordure encre, ombre pleine ; jaune = action principale.
///
/// Le bouton réagit dès le toucher (il s'enfonce et vibre légèrement), sans attendre le
/// serveur. Pendant une requête, `loading` affiche une roue et ignore les nouveaux appuis :
/// l'élève voit que son choix est pris en compte, même avec un réseau lent.
class NeoButton extends StatefulWidget {
  /// Crée un bouton ; `onPressed` null le désactive.
  const NeoButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color = Colors.white,
    this.textColor = Palette.ink,
    this.big = false,
    this.shadow = true,
    this.loading = false,
  });

  /// Bouton principal (jaune, grand, avec ombre).
  const NeoButton.primary({super.key, required this.label, required this.onPressed, this.loading = false})
    : color = Palette.yellow,
      textColor = Palette.ink,
      big = true,
      shadow = true;

  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final Color textColor;
  final bool big;
  final bool shadow;

  /// Requête en cours après l'appui : roue affichée, appuis ignorés.
  final bool loading;

  @override
  State<NeoButton> createState() => _NeoButtonState();
}

class _NeoButtonState extends State<NeoButton> {
  bool _pressed = false;

  void _press(bool down) {
    if (_pressed != down) setState(() => _pressed = down);
  }

  void _tap() {
    HapticFeedback.selectionClick();
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final enabled = w.onPressed != null && !w.loading;
    final down = _pressed || w.loading;
    final text = Text(
      w.label,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: w.big ? 17 : 15, fontWeight: FontWeight.w700, color: w.textColor),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: w.loading ? '${w.label}, envoi en cours' : w.label,
      child: Opacity(
        opacity: w.onPressed != null || w.loading ? 1 : 0.5,
        child: GestureDetector(
          onTapDown: enabled ? (_) => _press(true) : null,
          onTapUp: enabled ? (_) => _press(false) : null,
          onTapCancel: () => _press(false),
          onTap: enabled ? _tap : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 60),
            transform: Matrix4.translationValues(down && w.shadow ? 3 : 0, down && w.shadow ? 3 : 0, 0),
            constraints: BoxConstraints(minHeight: w.big ? 58 : 48),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: w.color,
              borderRadius: BorderRadius.circular(w.big ? 18 : 16),
              border: Border.fromBorderSide(neoBorder),
              boxShadow: w.shadow && !down ? neoShadow() : null,
            ),
            child: ExcludeSemantics(
              child: w.loading
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 10,
                      children: [
                        SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: w.textColor),
                        ),
                        Flexible(child: text),
                      ],
                    )
                  : text,
            ),
          ),
        ),
      ),
    );
  }
}

/// Lien discret souligné (« Me déconnecter », « Serveur »…).
class LinkButton extends StatelessWidget {
  /// Crée un lien.
  const LinkButton(this.label, {super.key, required this.onPressed, this.color = Palette.ink});

  final String label;
  final VoidCallback? onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: color),
    child: Text(
      label,
      style: TextStyle(
        decoration: TextDecoration.underline,
        decorationColor: color,
        fontSize: 15,
        color: color,
      ),
    ),
  );
}
