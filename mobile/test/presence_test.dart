import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripo_eleve/presence/presence.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Une fenêtre de 5 mesures. `gyro` en rad/s (null = pas de gyroscope), `acc` = (x, y, z).
String? window(
  PresenceMeter m, {
  double? gyro,
  (double, double, double) acc = (0, 6, 7),
  bool jitter = false,
}) {
  for (var i = 0; i < 5; i++) {
    if (gyro != null) m.addGyro(gyro, 0, 0);
    final wobble = jitter && i.isEven ? 0.4 : 0.0;
    m.addAccel(acc.$1, acc.$2 + wobble, acc.$3);
  }
  return m.endWindow();
}

const onTable = (0.0, 0.0, 9.81);

void main() {
  group('PresenceMeter', () {
    test('en main, face à soi : tout est bon et aucun avertissement', () {
      final m = PresenceMeter();
      for (var i = 0; i < 4; i++) {
        expect(window(m, gyro: 0.02), isNull.or(''));
      }
      final r = m.report();
      expect([r.hand, r.facing, r.hiddenMs], [1.0, 1.0, 0]);
    });

    test('posé sur la table : ni main ni face, avertissement après 4 fenêtres', () {
      final m = PresenceMeter();
      for (var i = 0; i < 3; i++) {
        expect(window(m, gyro: 0.001, acc: onTable), isNull);
      }
      expect(window(m, gyro: 0.001, acc: onTable), 'Prends ton téléphone en main.');
      final r = m.report();
      expect([r.hand, r.facing], [0.0, 0.0]);
    });

    test('tenu mais à plat avec tremblement : demande de lever le téléphone', () {
      final m = PresenceMeter();
      String? last;
      for (var i = 0; i < 4; i++) {
        last = window(m, gyro: 0.02, acc: onTable);
      }
      expect(last, 'Lève ton téléphone face à toi.');
      expect(m.report().hand, 1.0);
      expect(m.report().facing, 0.0);
    });

    test('rad/s converti en °/s : 0,006 rad/s ≈ 0,34 °/s dépasse 0,3 ; 0,004 rad/s non', () {
      final shaky = PresenceMeter()..addAll(gyro: 0.006);
      final still = PresenceMeter()..addAll(gyro: 0.004);
      shaky
        ..endWindow()
        ..addAll(gyro: 0.006)
        ..endWindow();
      still
        ..endWindow()
        ..addAll(gyro: 0.004)
        ..endWindow();
      expect(shaky.report().hand, 1.0);
      expect(still.report().hand, 0.0);
    });

    test('sans gyroscope : écart-type de l’accélération', () {
      final m = PresenceMeter();
      window(m, jitter: true);
      window(m);
      final r = m.report();
      expect(r.hand, 0.5);
      expect(r.facing, 1.0);
    });

    test('l’avertissement disparaît dès qu’une fenêtre est bonne', () {
      final m = PresenceMeter();
      for (var i = 0; i < 4; i++) {
        window(m, gyro: 0.001, acc: onTable);
      }
      expect(window(m, gyro: 0.02), '');
    });

    test('un seul échantillon d’accéléromètre trop faible est ignoré (gravité < 1)', () {
      final m = PresenceMeter()..addAccel(0, 0, 0.5);
      expect(m.endWindow(), isNull);
      expect(m.report().hand, isNull);
    });

    test('rapport : null sans assez de mesures, arrondi au centième sinon', () {
      final few = PresenceMeter();
      window(few, gyro: 0.02);
      expect(few.report().hand, isNull);
      final m = PresenceMeter();
      window(m, gyro: 0.02);
      window(m, gyro: 0.02);
      window(m, gyro: 0.001);
      expect(m.report().hand, 0.67);
    });

    test('rapport : null si moins de 30 % des fenêtres ont des mesures', () {
      final m = PresenceMeter();
      window(m, gyro: 0.02);
      window(m, gyro: 0.02);
      for (var i = 0; i < 8; i++) {
        m.endWindow();
      }
      expect(m.report().hand, isNull);
    });

    test('temps hors de l’appli compté, y compris s’il dure encore', () {
      final m = PresenceMeter();
      final t0 = DateTime(2026, 1, 1, 12);
      m.markHidden(t0);
      expect(m.markVisible(t0.add(const Duration(seconds: 3))), isTrue);
      expect(m.markVisible(t0.add(const Duration(seconds: 4))), isFalse);
      m.markHidden(t0.add(const Duration(seconds: 10)));
      expect(m.report(t0.add(const Duration(seconds: 12))).hiddenMs, 5000);
    });

    test('fenêtre cachée : pas comptée', () {
      final m = PresenceMeter();
      window(m, gyro: 0.02);
      window(m, gyro: 0.02);
      for (var i = 0; i < 20; i++) {
        m.endWindow(hidden: true);
      }
      expect(m.report().hand, 1.0);
    });

    test('toJson utilise hidden_ms', () {
      expect(const PresenceReport(hand: 0.5, hiddenMs: 7).toJson(), {
        'hand': 0.5,
        'facing': null,
        'hidden_ms': 7,
      });
    });
  });

  group('PresenceTracker', () {
    testWidgets('capteurs réels simulés : en main, puis rapport', (tester) async {
      final gyro = StreamController<GyroscopeEvent>();
      final accel = StreamController<AccelerometerEvent>();
      final tracker = PresenceTracker(gyro: gyro.stream, accel: accel.stream)..start();
      for (var w = 0; w < 3; w++) {
        for (var i = 0; i < 5; i++) {
          gyro.add(GyroscopeEvent(0.02, 0, 0, DateTime.now()));
          accel.add(AccelerometerEvent(0, 6, 7, DateTime.now()));
        }
        await tester.pump(const Duration(milliseconds: 10));
        await tester.pump(windowDuration);
      }
      final r = tracker.report();
      expect([r.hand, r.facing], [1.0, 1.0]);
      expect(tracker.warning.value, '');
      tracker.dispose();
      unawaited(gyro.close());
      unawaited(accel.close());
    });

    testWidgets('retour dans l’appli : message 4 s puis effacé', (tester) async {
      final tracker = PresenceTracker(
        gyro: const Stream<GyroscopeEvent>.empty(),
        accel: const Stream<AccelerometerEvent>.empty(),
      )..start();
      tracker.didChangeAppLifecycleState(AppLifecycleState.paused);
      tracker.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(tracker.warning.value, returnWarning);
      await tester.pump(const Duration(seconds: 3));
      expect(tracker.warning.value, returnWarning);
      await tester.pump(const Duration(seconds: 2));
      expect(tracker.warning.value, '');
      expect(tracker.report().hiddenMs, greaterThanOrEqualTo(0));
      tracker.dispose();
    });

    testWidgets('inactive (dialogue système) n’est pas une sortie', (tester) async {
      final tracker = PresenceTracker(
        gyro: const Stream<GyroscopeEvent>.empty(),
        accel: const Stream<AccelerometerEvent>.empty(),
      )..start();
      tracker.didChangeAppLifecycleState(AppLifecycleState.inactive);
      tracker.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(tracker.warning.value, '');
      expect(tracker.report().hiddenMs, 0);
      tracker.dispose();
    });

    testWidgets('paused et hidden comptent comme une sortie', (tester) async {
      final tracker = PresenceTracker(
        gyro: const Stream<GyroscopeEvent>.empty(),
        accel: const Stream<AccelerometerEvent>.empty(),
      )..start();
      for (final s in [AppLifecycleState.paused, AppLifecycleState.hidden]) {
        tracker.didChangeAppLifecycleState(s);
        tracker.didChangeAppLifecycleState(AppLifecycleState.resumed);
        expect(tracker.warning.value, returnWarning);
        await tester.pump(const Duration(seconds: 5));
      }
      tracker.dispose();
    });
  });
}

extension on PresenceMeter {
  /// Une fenêtre de 5 mesures de gyroscope constantes (rad/s), téléphone levé.
  void addAll({required double gyro}) {
    for (var i = 0; i < 5; i++) {
      addGyro(gyro, 0, 0);
      addAccel(0, 6, 7);
    }
  }
}

extension on Matcher {
  Matcher or(Object other) => anyOf(this, other);
}
