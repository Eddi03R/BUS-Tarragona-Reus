import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:reus_tarragona_bus/games/logic/archery_logic.dart';
import 'package:reus_tarragona_bus/games/logic/darts_logic.dart';

void main() {
  group('Tiro con l\'arco', () {
    test('punti per anello', () {
      expect(ArcheryGame.scoreAt(Offset.zero), 10);
      expect(ArcheryGame.scoreAt(const Offset(.05, 0)), 10);
      expect(ArcheryGame.scoreAt(const Offset(0, .15)), 9);
      expect(ArcheryGame.scoreAt(const Offset(.95, 0)), 1);
      expect(ArcheryGame.scoreAt(const Offset(1.2, 0)), 0);
    });

    test('partita: 5 volée, prima tu poi il telefono, vento nuovo a ogni volée', () {
      final g = ArcheryGame(1, Random(3));
      expect(g.turn, 0);
      for (var v = 1; v <= ArcheryGame.volleys; v++) {
        expect(g.volley, v);
        for (var i = 0; i < 3; i++) {
          g.shoot(Offset.zero);
        }
        expect(g.turn, 1);
        for (var i = 0; i < 3; i++) {
          g.shoot(const Offset(.15, 0));
        }
      }
      expect(g.isOver, isTrue);
      expect(g.total(0), 150);
      expect(g.total(1), 135);
      expect(g.winner, 0);
    });

    test('il telefono più bravo a difficile', () {
      double avg(int level) {
        final g = ArcheryGame(level, Random(7));
        var s = 0;
        for (var i = 0; i < 400; i++) {
          s += ArcheryGame.scoreAt(g.botShot());
        }
        return s / 400;
      }
      expect(avg(2), greaterThan(avg(0)));
    });
  });

  group('Freccette', () {
    test('settori', () {
      expect(DartsGame.targetAt(Offset.zero), const DartTarget(25, 2));
      expect(DartsGame.targetAt(const Offset(0, -.6)), const DartTarget(20, 3));
      expect(DartsGame.targetAt(const Offset(0, -.98)), const DartTarget(20, 2));
      expect(DartsGame.targetAt(const Offset(.4, 0)), const DartTarget(6, 1));
      expect(DartsGame.targetAt(const Offset(0, .4)), const DartTarget(3, 1));
      expect(DartsGame.targetAt(const Offset(0, 1.1)), isNull);
      for (final t in [const DartTarget(19, 3), const DartTarget(11, 2), const DartTarget(5, 1)]) {
        expect(DartsGame.targetAt(DartsGame.aimFor(t)), t);
      }
    });

    test('chiusure', () {
      expect(DartsGame.checkout(60, 3), [const DartTarget(20, 3)]);
      expect(DartsGame.checkout(170, 3)!.fold<int>(0, (a, t) => a + t.points), 170);
      expect(DartsGame.checkout(181, 3), isNull);
      expect(DartsGame.checkout(100, 1), isNull);
      expect(DartsGame.checkout(50, 1), [const DartTarget(25, 2)]);
    });

    test('sballato: sotto zero il turno non conta', () {
      final g = DartsGame(1)..left[0] = 40;
      g.throwAt(DartsGame.aimFor(const DartTarget(20, 1)));
      expect(g.left[0], 20);
      g.throwAt(DartsGame.aimFor(const DartTarget(20, 3)));
      expect(g.busted, isTrue);
      expect(g.left[0], 40);
      expect(g.turnDone, isTrue);
      g.nextTurn();
      expect(g.turn, 1);
    });

    test('vince chi arriva esattamente a 0', () {
      final g = DartsGame(1)..left[0] = 60;
      g.throwAt(DartsGame.aimFor(const DartTarget(20, 3)));
      expect(g.winner, 0);
    });

    test('il telefono finisce la partita', () {
      final g = DartsGame(2, Random(1));
      var turns = 0;
      while (!g.isOver && turns < 400) {
        if (g.turn == 0) {
          g.throwAt(const Offset(0, 2)); // tu sbagli sempre
        } else {
          g.throwAt(g.botShot());
        }
        if (g.turnDone) {
          g.nextTurn();
          turns++;
        }
      }
      expect(g.winner, 1);
    });
  });
}
