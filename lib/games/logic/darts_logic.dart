import 'dart:math';
import 'dart:ui' show Offset;

/// Un settore del bersaglio: [value] 1-20 o 25 (bull), [mult] 1, 2 (doppio), 3 (triplo).
class DartTarget {
  final int value, mult;
  const DartTarget(this.value, this.mult);
  int get points => value * mult;
  String get label => value == 25 ? (mult == 2 ? 'Bull' : '25') : '${const ['', '', 'D', 'T'][mult]}$value';
  @override
  bool operator ==(Object other) => other is DartTarget && other.value == value && other.mult == mult;
  @override
  int get hashCode => value * 4 + mult;
  @override
  String toString() => label;
}

/// Freccette, 301 contro il telefono: 3 freccette a turno, si chiude arrivando
/// esattamente a 0; se si va sotto zero il turno non conta ("sballato").
/// Coordinate normalizzate: (0,0) centro, 1 = bordo esterno del doppio.
class DartsGame {
  static const start = 301;
  static const numbers = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5];

  // raggi ufficiali (mm) rispetto al bordo del doppio (170 mm)
  static const rBull = 6.35 / 170, rOuterBull = 15.9 / 170;
  static const rTripleIn = 99 / 170, rTripleOut = 107 / 170, rDoubleIn = 162 / 170;

  final int level;
  final Random _rand;
  DartsGame(this.level, [Random? rand]) : _rand = rand ?? Random();

  final List<int> left = [start, start]; // [0] tu, [1] telefono
  int turn = 0;
  final List<DartTarget?> thrown = []; // freccette del turno in corso (null = fuori)
  int _turnStart = start;
  int? winner;
  bool busted = false; // l'ultimo turno è finito sballato

  bool get isOver => winner != null;

  /// Settore colpito in un punto (null = fuori bersaglio).
  static DartTarget? targetAt(Offset p) {
    final r = p.distance;
    if (r > 1) return null;
    if (r <= rBull) return const DartTarget(25, 2);
    if (r <= rOuterBull) return const DartTarget(25, 1);
    final angle = (atan2(p.dx, -p.dy) * 180 / pi + 360) % 360; // 0 = in alto, senso orario
    final n = numbers[((angle + 9) ~/ 18) % 20];
    final mult = r >= rDoubleIn ? 2 : (r >= rTripleIn && r <= rTripleOut ? 3 : 1);
    return DartTarget(n, mult);
  }

  /// Centro di un settore (dove mira chi vuole colpirlo).
  static Offset aimFor(DartTarget t) {
    if (t.value == 25) return Offset.zero;
    final r = switch (t.mult) { 2 => (rDoubleIn + 1) / 2, 3 => (rTripleIn + rTripleOut) / 2, _ => (rOuterBull + rTripleIn) / 2 };
    final a = numbers.indexOf(t.value) * 18 * pi / 180;
    return Offset(sin(a) * r, -cos(a) * r);
  }

  static final List<DartTarget> _all = [
    for (var m = 3; m >= 1; m--)
      for (var v = 20; v >= 1; v--) DartTarget(v, m),
    const DartTarget(25, 2),
    const DartTarget(25, 1),
  ];

  /// Freccette per chiudere esattamente [score] con al massimo [darts] freccette
  /// (le meno possibili, prima i settori più alti); null se non si può.
  static List<DartTarget>? checkout(int score, int darts) {
    if (score <= 0 || darts <= 0) return null;
    for (var n = 1; n <= darts; n++) {
      final r = _search(score, n);
      if (r != null) return r;
    }
    return null;
  }

  static List<DartTarget>? _search(int score, int n) {
    for (final t in _all) {
      if (n == 1) {
        if (t.points == score) return [t];
      } else if (t.points < score) {
        final rest = _search(score - t.points, n - 1);
        if (rest != null) return [t, ...rest];
      }
    }
    return null;
  }

  /// Consiglio per il prossimo tiro di chi è di turno.
  List<DartTarget> advice() {
    final darts = 3 - thrown.length;
    return checkout(left[turn], darts) ?? const [DartTarget(20, 3)];
  }

  /// Registra una freccetta; restituisce il settore colpito.
  DartTarget? throwAt(Offset p) {
    final t = targetAt(p);
    if (thrown.isEmpty) _turnStart = left[turn];
    thrown.add(t);
    final after = left[turn] - (t?.points ?? 0);
    busted = false;
    if (after < 0) {
      left[turn] = _turnStart; // sballato: il turno non conta
      busted = true;
    } else {
      left[turn] = after;
      if (after == 0) winner = turn;
    }
    return t;
  }

  /// Il turno passa all'altro giocatore (le freccette restano visibili finché non si tira ancora).
  bool get turnDone => thrown.length == 3 || busted || isOver;

  /// Pulisce il bersaglio e passa la mano.
  void nextTurn() {
    if (isOver) return;
    thrown.clear();
    busted = false;
    turn = 1 - turn;
  }

  /// Dove arriva la freccetta del telefono: mira al consiglio, con un errore.
  Offset botShot() {
    double g() => (_rand.nextDouble() + _rand.nextDouble() + _rand.nextDouble() - 1.5) / 1.5;
    final err = const [.16, .10, .06][level];
    return aimFor(advice().first) + Offset(g() * err, g() * err);
  }
}
