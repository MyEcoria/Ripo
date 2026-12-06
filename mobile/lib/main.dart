import 'package:material_ui/material_ui.dart';

import 'api/client.dart';
import 'api/server_address.dart';
import 'app_scope.dart';
import 'auth/session.dart';
import 'deep_link.dart';
import 'screens/connexion_screen.dart';
import 'screens/devoirs_screen.dart';
import 'theme.dart';

/// Point d'entrée : charge l'adresse du serveur et la session en cache, puis lance l'app.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient(baseUrl: await loadServerUrl());
  final session = Session(api: api, store: DeviceSessionStore());
  await session.restore();
  runApp(RipoApp(session: session));
}

/// Application Ripo élève.
class RipoApp extends StatefulWidget {
  /// Crée l'app autour d'une session.
  const RipoApp({super.key, required this.session});

  final Session session;

  @override
  State<RipoApp> createState() => _RipoAppState();
}

class _RipoAppState extends State<RipoApp> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSession);
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    super.dispose();
  }

  /// À la déconnexion, referme les écrans ouverts : on retombe sur Connexion.
  void _onSession() {
    if (widget.session.user == null) _navigator.currentState?.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) => SessionScope(
    session: widget.session,
    child: MaterialApp(
      navigatorKey: _navigator,
      title: 'Ripo',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      onGenerateRoute: _route,
      onUnknownRoute: (_) => _home(),
      onGenerateInitialRoutes: (name) => [_home(), ?deepLinkRoute(name)],
    ),
  );

  /// Écran d'accueil : Connexion ou Devoirs selon la session.
  Route<void> _home() => MaterialPageRoute<void>(
    settings: const RouteSettings(name: '/'),
    builder: (_) => ListenableBuilder(
      listenable: widget.session,
      builder: (_, _) => widget.session.user == null ? const ConnexionScreen() : const DevoirsScreen(),
    ),
  );

  /// Route nommée : accueil ou lien profond ; null laisse `onUnknownRoute` répondre.
  Route<void>? _route(RouteSettings settings) =>
      settings.name == '/' ? _home() : deepLinkRoute(settings.name);
}
