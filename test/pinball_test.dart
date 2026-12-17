import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:reus_tarragona_bus/games/logic/pinball_logic.dart';

/// Un giocatore automatico: alza la paletta quando la palla scende vicino.
void _bot(PinballGame g) {
  for (final f in g.flippers) {
    final near = f.left ? (g.bx < 138 && g.bx > 50) : (g.bx >= 138 && g.bx < 226);
    g.hold(f.left, !g.inLane && near && g.by > 438 && g.by < 486 && g.vy > 0);
  }
}

void main() {
  test('flipper: la partita finisce dopo 3 palle e dà punti', () {
    final g = PinballGame(Random(1));
    final seen = <PinEvent>{};
    var t = 0.0;
    while (!g.over && t < 600) {
      if (t < 25) {
        _bot(g);
      } else {
        g.hold(true, false); // poi smette di giocare e le palle cadono
        g.hold(false, false);
      }
      g.step(1 / 60);
      seen.addAll(g.takeEvents().map((e) => e.$1));
      t += 1 / 60;
    }
    expect(g.over, isTrue, reason: 'partita non conclusa in 10 minuti');
    expect(g.score, greaterThan(0));
    expect(seen, containsAll([PinEvent.launch, PinEvent.flipper, PinEvent.bumper, PinEvent.drain, PinEvent.over]));
    expect(g.ballNo, 3);
  });

  test('palla in più: dopo la fine si riparte con una quarta palla e il punteggio resta', () {
    final g = PinballGame(Random(2));
    var t = 0.0;
    while (!g.over && t < 600) {
      g.step(1 / 60); // senza giocare: le palle cadono
      t += 1 / 60;
    }
    expect(g.over, isTrue);
    final score = g.score;
    g.addExtraBall();
    expect(g.over, isFalse);
    expect(g.ballsTotal, 4);
    expect(g.ballNo, 4);
    expect(g.score, score);
    var n = 0;
    while (!g.over && n < 60 * 120) {
      g.step(1 / 60);
      n++;
    }
    expect(g.over, isTrue);
  });

  test('la palla parte dalla corsia e non esce mai dal tavolo', () {
    final g = PinballGame(Random(3));
    var maxX = 0.0, minX = 999.0, minY = 999.0;
    for (var i = 0; i < 60 * 40 && !g.over; i++) {
      _bot(g);
      g.step(1 / 60);
      if (!g.inLane) {
        maxX = max(maxX, g.bx);
        minX = min(minX, g.bx);
        minY = min(minY, g.by);
      }
    }
    expect(maxX, lessThan(PinballGame.w));
    expect(minX, greaterThan(0));
    expect(minY, greaterThan(0));
  });

  test('fermate: accenderle tutte alza il moltiplicatore (fino a x3)', () {
    final g = PinballGame(Random(4));
    for (var i = 0; i < 5; i++) {
      g.inLane = false;
      for (final s in g.stops) {
        g.bx = s.x;
        g.by = s.y - 10;
        g.vx = 0;
        g.vy = 200;
        g.step(1 / 60);
      }
    }
    expect(g.mult, 3);
  });
}
