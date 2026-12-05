import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Bouton « néo-brutal » : bordure encre, ombre pleine ; jaune = action principale.
class NeoButton extends StatelessWidget {
  /// Crée un bouton ; `onPressed` null le désactive.
  const NeoButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color = Colors.white,
    this.textColor = Palette.ink,
    this.big = false,
    this.shadow = true,
  });

  /// Bouton principal (jaune, grand, avec ombre).
  const NeoButton.primary({super.key, required this.label, required this.onPressed})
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

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: GestureDetector(
          onTap: onPressed,
          child: Container(
            constraints: BoxConstraints(minHeight: big ? 58 : 48),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(big ? 18 : 16),
              border: Border.fromBorderSide(neoBorder),
              boxShadow: shadow ? neoShadow() : null,
            ),
            child: ExcludeSemantics(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: big ? 17 : 15, fontWeight: FontWeight.w700, color: textColor),
              ),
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
