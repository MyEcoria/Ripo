import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Carte « néo-brutal » : fond blanc par défaut, bordure encre, coins arrondis.
class NeoCard extends StatelessWidget {
  /// Crée une carte ; `onTap` la rend cliquable.
  const NeoCard({
    super.key,
    required this.child,
    this.color = Colors.white,
    this.radius = 20,
    this.shadow = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    this.onTap,
  });

  final Widget child;
  final Color color;
  final double radius;

  /// Ombre pleine décalée (cartes mises en avant).
  final bool shadow;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.fromBorderSide(neoBorder),
        boxShadow: shadow ? neoShadow(6) : null,
      ),
      child: child,
    );
    return onTap == null ? box : GestureDetector(onTap: onTap, child: box);
  }
}

/// Jauge de progression (niveau/XP) violette sur fond lavande.
class ProgressBar extends StatelessWidget {
  /// Crée une jauge pour `value` sur `max`.
  const ProgressBar({super.key, required this.value, required this.max});

  final int value;
  final int max;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(99),
    child: LinearProgressIndicator(
      value: max <= 0 ? 0 : (value / max).clamp(0.0, 1.0),
      minHeight: 12,
      backgroundColor: Palette.lavender,
      color: Palette.violet,
    ),
  );
}

/// Carte niveau + XP ; cliquable vers les récompenses si `onTap` est fourni.
class XpCard extends StatelessWidget {
  /// Crée la carte à partir des valeurs de l'élève.
  const XpCard({super.key, required this.level, required this.inLevel, required this.per, this.onTap});

  final int level;
  final int inLevel;
  final int per;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => NeoCard(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Niveau $level', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('$inLevel / $per XP', style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        ProgressBar(value: inLevel, max: per),
        if (onTap != null) const Text('Mes récompenses →', style: Txt.small),
      ],
    ),
  );
}

/// Bulle de dialogue à côté de Ripo.
class Bubble extends StatelessWidget {
  /// Crée une bulle avec un texte.
  const Bubble(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => NeoCard(
    color: Colors.white,
    radius: 18,
    padding: const EdgeInsets.all(14),
    child: Text(text, style: Txt.body),
  );
}
