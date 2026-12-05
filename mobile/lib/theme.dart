import 'package:material_ui/material_ui.dart';

/// Couleurs de la charte Ripo (identiques au site web).
abstract final class Palette {
  static const ink = Color(0xFF17132E);
  static const violet = Color(0xFF5B3DF5);
  static const yellow = Color(0xFFFFD23F);
  static const pink = Color(0xFFFF9DBB);
  static const heart = Color(0xFFFF5C8A);
  static const bg = Color(0xFFF5F3FF);
  static const blue = Color(0xFFCFE0FF);
  static const lavender = Color(0xFFE4DEFF);
  static const error = Color(0xFF8A1C4A);
}

/// Ombre pleine « néo-brutal » décalée vers le bas.
List<BoxShadow> neoShadow([double dy = 5]) => [BoxShadow(color: Palette.ink, offset: Offset(0, dy))];

/// Bordure encre de 2 px.
const BorderSide neoBorder = BorderSide(color: Palette.ink, width: 2);

/// Styles de texte : police système en gras.
abstract final class Txt {
  static const title = TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Palette.ink, height: 1.1);
  static const heading = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.ink);
  static const body = TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.ink);
  static const small = TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: Palette.ink);
  static const error = TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Palette.error);
}

/// Thème global de l'app.
ThemeData buildTheme() {
  return ThemeData(
    scaffoldBackgroundColor: Palette.bg,
    colorScheme: ColorScheme.fromSeed(seedColor: Palette.violet, surface: Palette.bg),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: neoBorder),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: neoBorder),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Palette.violet, width: 3),
      ),
    ),
  );
}
