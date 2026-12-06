import 'package:material_ui/material_ui.dart';

import 'screens/confirmation_screen.dart';

/// Longueur maximale acceptée pour un jeton de lien (protège contre les liens absurdes).
const _maxTokenLength = 512;

/// Écran ouvert par un lien `ripo://app/confirmer?token=…` (le moteur donne `/confirmer?token=…`).
/// Renvoie null si la route n'est pas un lien de confirmation valide.
Route<void>? deepLinkRoute(String? name) {
  final uri = name == null ? null : Uri.tryParse(name);
  if (uri == null || uri.path != '/confirmer') return null;
  final token = uri.queryParameters['token'];
  if (token == null || token.isEmpty || token.length > _maxTokenLength) return null;
  return MaterialPageRoute<void>(
    settings: const RouteSettings(name: '/confirmer'),
    builder: (_) => ConfirmationScreen(token: token),
  );
}
