import 'package:material_ui/material_ui.dart';

import 'auth/session.dart';

/// Donne la `Session` (et son `ApiClient`) à tous les écrans.
class SessionScope extends InheritedNotifier<Session> {
  /// Enveloppe `child` avec la session.
  const SessionScope({super.key, required Session session, required super.child}) : super(notifier: session);

  /// Session courante : `SessionScope.of(context).api` pour appeler le serveur.
  static Session of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}
