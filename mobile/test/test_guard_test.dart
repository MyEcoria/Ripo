import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripo_eleve/games/test_guard.dart';

void main() {
  testWidgets('actif : paused ou hidden appelle onLeave une seule fois', (tester) async {
    var left = 0;
    final guard = TestGuard(onLeave: () => left++)..active = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(left, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    guard.active = true;
    guard.didChangeAppLifecycleState(AppLifecycleState.hidden);
    guard.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(left, 2);
    guard.dispose();
  });

  testWidgets('inactif ou simple « inactive » : rien ne se passe', (tester) async {
    var left = 0;
    final guard = TestGuard(onLeave: () => left++);
    guard.didChangeAppLifecycleState(AppLifecycleState.paused);
    guard.active = true;
    guard.didChangeAppLifecycleState(AppLifecycleState.inactive);
    expect(left, 0);
    expect(guard.active, isTrue);
    guard.dispose();
  });

  testWidgets('onResume est appelé au retour dans l’appli', (tester) async {
    var resumed = 0;
    final guard = TestGuard(onLeave: () {}, onResume: () => resumed++);
    guard.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(resumed, 1);
    guard.dispose();
  });
}
