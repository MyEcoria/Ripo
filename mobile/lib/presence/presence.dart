/// Capteurs de mouvement pendant une manche (mêmes seuils que frontend/src/presence.ts).
///
/// Seules des proportions quittent le téléphone ; aucune mesure brute, aucune image.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Durée d'une fenêtre de mesures.
const windowDuration = Duration(milliseconds: 500);

/// Rotation moyenne (°/s) au-dessus de laquelle le téléphone tremble : il est tenu en main.
const tremorDeg = 0.3;

/// Sans gyroscope : écart-type de l'accélération (m/s²) d'un téléphone tenu en main.
const tremorAcc = 0.03;

/// Part de la gravité sur l'axe de l'écran au-delà de laquelle le téléphone est à plat.
const flatShare = 0.93;

/// Fenêtres ratées d'affilée avant d'avertir l'élève (2 s).
const warnAfter = 4;

/// Il faut des mesures sur au moins cette part des fenêtres pour juger.
const minSensed = 0.3;

/// Message affiché au retour dans l'appli.
const returnWarning = 'Reste dans l’application pendant le jeu.';

/// Durée d'affichage du message de retour.
const returnWarningDuration = Duration(seconds: 4);

/// Résumé d'une manche envoyé au serveur : proportions 0–1 (ou null) et temps hors appli.
class PresenceReport {
  /// Construit un résumé.
  const PresenceReport({this.hand, this.facing, this.hiddenMs = 0});

  final double? hand;
  final double? facing;
  final int hiddenMs;

  /// Corps JSON `presence` attendu par le serveur.
  Map<String, dynamic> toJson() => {'hand': hand, 'facing': facing, 'hidden_ms': hiddenMs};
}

double _mean(List<double> xs) => xs.reduce((a, b) => a + b) / xs.length;

double _std(List<double> xs) {
  final m = _mean(xs);
  return math.sqrt(_mean([for (final x in xs) (x - m) * (x - m)]));
}

double _norm(double x, double y, double z) => math.sqrt(x * x + y * y + z * z);

/// Logique pure : accumule des échantillons, juge les fenêtres de 500 ms, produit le résumé.
class PresenceMeter {
  final List<double> _rot = [];
  final List<double> _mags = [];
  final List<double> _tilts = [];
  int _windows = 0;
  int _sensed = 0;
  int _hand = 0;
  int _facing = 0;
  int _misses = 0;
  int _hiddenMs = 0;
  DateTime? _hiddenAt;

  /// Gyroscope en rad/s (sensors_plus) : converti en °/s.
  void addGyro(double x, double y, double z) => _rot.add(_norm(x, y, z) * 180 / math.pi);

  /// Accéléromètre en m/s², gravité comprise ; ignoré si presque nul.
  void addAccel(double x, double y, double z) {
    final m = _norm(x, y, z);
    if (m <= 1) return;
    _mags.add(m);
    _tilts.add(z.abs() / m);
  }

  /// Ferme la fenêtre. Renvoie null (rien à changer), '' (effacer l'avertissement) ou un avertissement.
  String? endWindow({bool hidden = false}) {
    String? hint;
    if (!hidden) {
      _windows++;
      if (_mags.length >= 3) hint = _judge();
    }
    _rot.clear();
    _mags.clear();
    _tilts.clear();
    return hint;
  }

  String? _judge() {
    _sensed++;
    final hand = _rot.length >= 3 ? _mean(_rot) > tremorDeg : _std(_mags) > tremorAcc;
    final facing = _mean(_tilts) < flatShare;
    if (hand) _hand++;
    if (facing) _facing++;
    _misses = hand && facing ? 0 : _misses + 1;
    if (_misses == 0) return '';
    if (_misses >= warnAfter) {
      return !hand ? 'Prends ton téléphone en main.' : 'Lève ton téléphone face à toi.';
    }
    return null;
  }

  /// L'appli quitte l'écran à l'instant `now`.
  void markHidden(DateTime now) => _hiddenAt ??= now;

  /// L'appli revient ; renvoie vrai si elle avait été quittée.
  bool markVisible(DateTime now) {
    final at = _hiddenAt;
    if (at == null) return false;
    _hiddenMs += now.difference(at).inMilliseconds;
    _hiddenAt = null;
    return true;
  }

  /// Résumé de la manche (proportions arrondies au centième, null si trop peu de mesures).
  PresenceReport report([DateTime? now]) {
    final at = _hiddenAt;
    final hidden = _hiddenMs + (at == null ? 0 : (now ?? DateTime.now()).difference(at).inMilliseconds);
    final ok = _sensed >= 2 && _sensed >= _windows * minSensed;
    double? share(int n) => ok ? (n / _sensed * 100).round() / 100 : null;
    return PresenceReport(hand: share(_hand), facing: share(_facing), hiddenMs: hidden);
  }
}

/// Branche un `PresenceMeter` sur les capteurs et sur le cycle de vie de l'appli.
class PresenceTracker with WidgetsBindingObserver {
  /// Crée un suiveur ; les flux de capteurs sont injectables pour les tests.
  PresenceTracker({Stream<GyroscopeEvent>? gyro, Stream<AccelerometerEvent>? accel})
    : _gyroStream = gyro,
      _accelStream = accel;

  final Stream<GyroscopeEvent>? _gyroStream;
  final Stream<AccelerometerEvent>? _accelStream;

  /// Avertissement à afficher ('' = rien).
  final ValueNotifier<String> warning = ValueNotifier('');

  PresenceMeter _meter = PresenceMeter();
  final List<StreamSubscription<Object?>> _subs = [];
  Timer? _tick;
  Timer? _clear;
  bool _hidden = false;
  bool _running = false;

  /// Commence une manche : remet les totaux à zéro et écoute les capteurs.
  void start() {
    stop();
    _meter = PresenceMeter();
    _running = true;
    _hidden = false;
    _listen(
      _gyroStream ?? gyroscopeEventStream(samplingPeriod: SensorInterval.uiInterval),
      (GyroscopeEvent e) => _meter.addGyro(e.x, e.y, e.z),
    );
    _listen(
      _accelStream ?? accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval),
      (AccelerometerEvent e) => _meter.addAccel(e.x, e.y, e.z),
    );
    _tick = Timer.periodic(windowDuration, (_) => _onTick());
    WidgetsBinding.instance.addObserver(this);
  }

  void _listen<T>(Stream<T> stream, void Function(T) onData) {
    _subs.add(stream.listen(onData, onError: (Object _) {}, cancelOnError: false));
  }

  /// Termine la manche : coupe les capteurs et efface l'avertissement (les totaux restent lisibles).
  void stop() {
    if (_running) WidgetsBinding.instance.removeObserver(this);
    _running = false;
    _tick?.cancel();
    _clear?.cancel();
    _tick = _clear = null;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    warning.value = '';
  }

  /// Libère le suiveur.
  void dispose() {
    stop();
    warning.dispose();
  }

  /// Résumé de la manche en cours, à joindre à la réponse.
  PresenceReport report() => _meter.report();

  void _onTick() {
    final hint = _meter.endWindow(hidden: _hidden);
    if (hint == null) return;
    if (hint.isEmpty && _clear != null) return;
    warning.value = hint;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // `inactive` (dialogue système, volet de notifications) n'est pas une sortie.
    final away = state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
    if (away) {
      _hidden = true;
      _meter.markHidden(DateTime.now());
    } else if (state == AppLifecycleState.resumed) {
      _hidden = false;
      if (_meter.markVisible(DateTime.now())) _showReturnWarning();
    }
  }

  void _showReturnWarning() {
    warning.value = returnWarning;
    _clear?.cancel();
    _clear = Timer(returnWarningDuration, () {
      _clear = null;
      warning.value = '';
    });
  }
}
