import 'dart:math';

/// Cosa è successo durante un passo della simulazione (suoni, scossoni, punteggi grandi).
enum PinEvent { launch, flipper, bumper, sling, stop, stopsDone, letter, busBonus, drain, over }

class PinWall {
  final double x1, y1, x2, y2, e, k;
  const PinWall(this.x1, this.y1, this.x2, this.y2, [this.e = .4, this.k = 0]);
}

class PinBumper {
  final double x, y, r;
  double p = 0; // impulso visivo 1 → 0
  PinBumper(this.x, this.y, this.r);
}

class PinStop {
  final double x, y, r;
  bool lit = false;
  double p = 0;
  PinStop(this.x, this.y, this.r);
}

class PinLetter {
  final double x, y;
  final String c;
  bool lit = false;
  PinLetter(this.x, this.y, this.c);
}

class PinFlipper {
  final double px, py, len, restA, upA;
  final bool left;
  double a, w = 0;
  bool up = false;
  PinFlipper(this.px, this.py, this.len, this.restA, this.upA, this.left) : a = restA;
  Point<double> get tip => Point(px + len * cos(a), py + len * sin(a));
}

/// Il flipper: fisica del tavolo (palla, paraurti, fermate, lettere B-U-S, palette)
/// senza grafica. Spazio virtuale 300 × 520 (y verso il basso). Tre palle a partita;
/// una quarta si guadagna con la pubblicità ([addExtraBall]).
class PinballGame {
  static const w = 300.0, h = 520.0, r = 7.0, g = 900.0;
  static const laneX = 274.0, laneY = 483.0;
  static const stopsBonus = 500, busBonus = 5000;

  final Random _rng;
  final List<PinWall> walls = [];
  final List<PinBumper> bumpers = [PinBumper(98, 200, 17), PinBumper(178, 200, 17), PinBumper(138, 256, 17)];
  final List<PinStop> stops = [PinStop(68, 296, 9), PinStop(138, 318, 9), PinStop(208, 296, 9)];
  final List<PinLetter> letters = [PinLetter(98, 96, 'B'), PinLetter(138, 96, 'U'), PinLetter(178, 96, 'S')];
  final List<PinFlipper> flippers = [
    PinFlipper(74, 462, 54, .49, -.42, true),
    PinFlipper(202, 462, 54, pi - .49, pi + .42, false),
  ];
  final List<(PinEvent, int)> events = [];

  int score = 0, ballNo = 1, ballsTotal = 3, mult = 1;
  bool over = false;
  double bx = laneX, by = laneY, vx = 0, vy = 0;
  bool inLane = true;
  double laneT = 0;
  double _still = 0;
  final List<Point<double>> trail = [];

  PinballGame([Random? rng]) : _rng = rng ?? Random() {
    void seg(double x1, double y1, double x2, double y2, [double e = .4, double k = 0]) =>
        walls.add(PinWall(x1, y1, x2, y2, e, k));
    seg(14, 424, 14, 150);
    var px = 286.0, py = 150.0;
    const n = 30;
    for (var i = 1; i <= n; i++) {
      final t = pi * i / n, x = 150 + 136 * cos(t), y = 150 - 136 * sin(t);
      seg(px, py, x, y, .3);
      px = x;
      py = y;
    }
    seg(286, 150, 286, 490);
    seg(262, 490, 286, 490);
    seg(262, 490, 262, 178);
    // le guide finiscono sopra il perno (6 px) per fare un tutt'uno col bordo alto della paletta
    seg(14, 424, 74, 456, .35);
    seg(262, 424, 202, 456, .35);
    seg(28, 336, 56, 392, .4, 230);
    seg(248, 336, 220, 392, .4, 230);
  }

  /// Si può ancora giocare (palla in campo o in attesa di lancio).
  bool get playing => !over;

  /// La palla in più (una sola per partita, la decide la schermata).
  void addExtraBall() {
    if (!over) return;
    ballsTotal++;
    ballNo = ballsTotal;
    over = false;
    _toLane();
  }

  void _toLane() {
    inLane = true;
    laneT = 0;
    bx = laneX;
    by = laneY;
    vx = vy = 0;
    trail.clear();
  }

  /// Tocco sulla paletta [left] (true) o destra (false).
  void hold(bool left, bool down) {
    final f = flippers[left ? 0 : 1];
    if (down && !f.up && !over) events.add((PinEvent.flipper, left ? 0 : 1));
    f.up = down;
    if (down && inLane && laneT > .25 && !over) launchNow();
  }

  void launchNow() {
    if (!inLane || over) return;
    inLane = false;
    vy = -(960 + _rng.nextDouble() * 30);
    events.add((PinEvent.launch, 0));
  }

  void _add(int n) => score += n * mult;

  /// Un passo di [dt] secondi (a sua volta diviso in 8 per non far passare la palla attraverso i muri).
  void step(double dt) {
    dt = dt.clamp(0.0, 0.033);
    const n = 8;
    for (var i = 0; i < n; i++) {
      _sub(dt / n);
    }
    trail.add(Point(bx, by));
    if (trail.length > 10) trail.removeAt(0);
    for (final b in bumpers) {
      b.p *= pow(.9, dt * 60).toDouble();
    }
    for (final s in stops) {
      s.p *= pow(.9, dt * 60).toDouble();
    }
  }

  void _sub(double dt) {
    for (final f in flippers) {
      final tgt = f.up ? f.upA : f.restA, d = tgt - f.a;
      final m = d.sign * min(d.abs(), 20 * dt);
      f.a += m;
      f.w = m / dt;
    }
    if (over) return;
    if (inLane) {
      laneT += dt;
      bx = laneX;
      by = laneY;
      vx = vy = 0;
      if (laneT > 1.1) launchNow();
      return;
    }
    vy += g * dt;
    bx += vx * dt;
    by += vy * dt;
    final sp = sqrt(vx * vx + vy * vy);
    if (sp > 1300) {
      vx *= 1300 / sp;
      vy *= 1300 / sp;
    }
    for (final wl in walls) {
      _hitSeg(wl.x1, wl.y1, wl.x2, wl.y2, wl.e, wl.k, 0, null);
    }
    for (final f in flippers) {
      final t = f.tip;
      _hitSeg(f.px, f.py, t.x, t.y, .35, 0, 5, (cx, cy) => Point(-f.w * (cy - f.py), f.w * (cx - f.px)));
    }
    for (var i = 0; i < bumpers.length; i++) {
      final b = bumpers[i];
      if (_hitCircle(b.x, b.y, b.r, 300)) {
        b.p = 1;
        _add(100);
        events.add((PinEvent.bumper, i));
      }
    }
    for (final s in stops) {
      if (_hitCircle(s.x, s.y, s.r, 120)) {
        s.p = 1;
        if (!s.lit) {
          s.lit = true;
          _add(50);
        }
        events.add((PinEvent.stop, 0));
        if (stops.every((x) => x.lit)) {
          for (final x in stops) {
            x.lit = false;
          }
          mult = min(3, mult + 1);
          _add(stopsBonus);
          events.add((PinEvent.stopsDone, mult));
        }
      }
    }
    for (final l in letters) {
      if (!l.lit && sqrt(pow(bx - l.x, 2) + pow(by - l.y, 2)) < 13) {
        l.lit = true;
        _add(250);
        events.add((PinEvent.letter, 0));
        if (letters.every((x) => x.lit)) {
          _add(busBonus);
          events.add((PinEvent.busBonus, busBonus * mult));
          // restano accese un istante (la schermata le vede), poi si spengono al prossimo passo utile
          _busReset = true;
        }
      }
    }
    if (_busReset && !letters.any((x) => !x.lit)) {
      _busTimer += dt;
      if (_busTimer > .7) {
        _busReset = false;
        _busTimer = 0;
        for (final l in letters) {
          l.lit = false;
        }
      }
    }
    if (bx > 262 && by > 400 && vy > 0) {
      inLane = true;
      laneT = 0;
    }
    final slow = sqrt(vx * vx + vy * vy) < 14 && by < 400;
    _still = slow ? _still + dt : 0;
    if (_still > 1.4) {
      vx += (_rng.nextDouble() - .5) * 300;
      vy -= 150;
      _still = 0;
    }
    if (by > h + 12) _drain();
  }

  bool _busReset = false;
  double _busTimer = 0;

  void _drain() {
    events.add((PinEvent.drain, 0));
    if (ballNo >= ballsTotal) {
      over = true;
      events.add((PinEvent.over, 0));
      _toLane();
      return;
    }
    ballNo++;
    _toLane();
  }

  bool _hitSeg(double x1, double y1, double x2, double y2, double e, double k, double thick,
      Point<double> Function(double, double)? surf) {
    final dx = x2 - x1, dy = y2 - y1, l2 = dx * dx + dy * dy;
    final t = (((bx - x1) * dx + (by - y1) * dy) / l2).clamp(0.0, 1.0);
    final cx = x1 + t * dx, cy = y1 + t * dy;
    var nx = bx - cx, ny = by - cy;
    final d = sqrt(nx * nx + ny * ny), rr = r + thick;
    if (d >= rr || d == 0) return false;
    nx /= d;
    ny /= d;
    bx = cx + nx * rr;
    by = cy + ny * rr;
    final s = surf == null ? const Point(0.0, 0.0) : surf(cx, cy);
    final vn = (vx - s.x) * nx + (vy - s.y) * ny;
    if (vn < 0) {
      vx -= (1 + e) * vn * nx;
      vy -= (1 + e) * vn * ny;
      if (k > 0) {
        vx += nx * k;
        vy += ny * k;
        _add(10);
        events.add((PinEvent.sling, 0));
      }
    }
    return true;
  }

  bool _hitCircle(double cx, double cy, double cr, double kick) {
    final dx = bx - cx, dy = by - cy, d = sqrt(dx * dx + dy * dy), rr = r + cr;
    if (d >= rr || d == 0) return false;
    final nx = dx / d, ny = dy / d;
    bx = cx + nx * rr;
    by = cy + ny * rr;
    final vn = vx * nx + vy * ny;
    if (vn < 0) {
      vx -= 2 * vn * nx;
      vy -= 2 * vn * ny;
    }
    vx += nx * kick;
    vy += ny * kick;
    return true;
  }

  /// Gli eventi accumulati dall'ultima chiamata (svuota la lista).
  List<(PinEvent, int)> takeEvents() {
    final e = List<(PinEvent, int)>.of(events);
    events.clear();
    return e;
  }
}
