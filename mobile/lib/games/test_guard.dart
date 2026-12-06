import 'package:flutter/widgets.dart';

import '../api/client.dart';

/// Surveille le cycle de vie : quitter l'appli (`paused` ou `hidden`) pendant un test l'annule.
///
/// `inactive` (dialogue système, volet de notifications) n'est pas une sortie.
class TestGuard with WidgetsBindingObserver {
  /// Crée la garde et l'attache à l'appli ; `onLeave` n'est appelé qu'une fois par test.
  TestGuard({required this.onLeave, this.onResume}) {
    WidgetsBinding.instance.addObserver(this);
  }

  /// Appelé quand l'élève quitte l'appli alors que `active` est vrai.
  final VoidCallback onLeave;

  /// Appelé quand l'appli revient au premier plan.
  final VoidCallback? onResume;

  /// Vrai tant qu'un test est en cours.
  bool active = false;

  /// Détache la garde de l'appli.
  void dispose() => WidgetsBinding.instance.removeObserver(this);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return onResume?.call();
    final away = state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
    if (!away || !active) return;
    active = false;
    onLeave();
  }
}

/// Requête d'annulation envoyée sans attendre, avec un seul nouvel essai au retour dans l'appli.
class AbandonRequest {
  /// Prépare un POST vers `path` (ex. `/hunts/h1/abandon`).
  AbandonRequest(this._api, this._path);

  final ApiClient _api;
  final String _path;
  bool _failed = false;

  /// Envoie la requête ; une erreur est mémorisée pour [retry].
  void send() {
    _api.post(_path).then<void>((_) => _failed = false).catchError((Object _) => _failed = true);
  }

  /// Renvoie la requête une fois si la première a échoué.
  void retry() {
    if (!_failed) return;
    _failed = false;
    _api.post(_path).then<void>((_) {}).catchError((Object _) {});
  }
}
