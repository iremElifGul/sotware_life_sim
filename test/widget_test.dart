import 'package:dev_life/game/game.dart';
import 'package:dev_life/game/puzzles.dart';
import 'package:dev_life/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('oyun açılır ve HUD görünür', (tester) async {
    await tester.pumpWidget(const DevLifeApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Gün 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('oyuncu duvardan ve masadan geçemez', () {
    final g = Game()..move = const Offset(0, -1);
    for (var i = 0; i < 300; i++) {
      g.update(0.05);
    }
    expect(g.cam.z, greaterThanOrEqualTo(0.8 + Game.radius - 1e-9));
    g.dispose();
  });

  test('bulmacaların hatalı satırı geçerli', () {
    for (final p in puzzles) {
      expect(p.bug, inInclusiveRange(0, p.lines.length - 1));
    }
  });
}
