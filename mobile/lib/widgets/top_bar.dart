import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Barre du haut : bouton retour + titre.
class TopBar extends StatelessWidget {
  /// Crée la barre ; `light` pour un fond sombre.
  const TopBar({super.key, required this.title, this.light = false});

  final String title;
  final bool light;

  @override
  Widget build(BuildContext context) {
    final color = light ? Colors.white : Palette.ink;
    return Row(
      children: [
        IconButton(
          tooltip: 'Retour',
          icon: Icon(Icons.chevron_left, size: 32, color: color),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        Expanded(
          child: Text(title, style: Txt.heading.copyWith(color: color, fontSize: 24)),
        ),
      ],
    );
  }
}
