import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'logic/pinball_logic.dart';

/// Le due ambientazioni del tavolo, scelte prima della partita.
enum PinTheme { neon, day }

Color _c(int rgb, [double a = 1]) => Color(0xFF000000 | rgb).withValues(alpha: a);

Paint _fill(Color c, {Shader? shader, double blur = 0}) => Paint()
  ..color = c
  ..shader = shader
  ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;

Paint _line(Color c, double w, {Shader? shader, double blur = 0}) => Paint()
  ..color = c
  ..shader = shader
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;

Shader _lin(Offset a, Offset b, List<Color> cs, [List<double>? st]) => ui.Gradient.linear(a, b, cs, st);
Shader _rad(Offset c, double r, List<Color> cs, [List<double>? st, Offset? focal]) =>
    ui.Gradient.radial(c, r, cs, st, TileMode.clamp, null, focal, 0);

void _text(Canvas c, String s, Offset at, double size, Color col,
    {FontWeight w = FontWeight.w900, double spacing = 0, List<Shadow>? shadows}) {
  final tp = TextPainter(
    text: TextSpan(
        text: s,
        style: TextStyle(fontSize: size, fontWeight: w, color: col, letterSpacing: spacing, shadows: shadows, height: 1)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
}

void _neon(Canvas c, Color col, double w, Path p, {double blur = 6}) {
  c.drawPath(p, _line(col.withValues(alpha: .9), w * 2.4, blur: blur));
  c.drawPath(p, _line(col, w));
  c.drawPath(p, _line(Colors.white.withValues(alpha: .7), w * .35));
}

Path _arcPath(double cx, double cy, double r, double a1, double a2) =>
    Path()..addArc(Rect.fromCircle(center: Offset(cx, cy), radius: r), a1, a2 - a1);

Path _tablePath() => Path()
  ..moveTo(14, PinballGame.h + 4)
  ..lineTo(14, 150)
  ..arcTo(Rect.fromCircle(center: const Offset(150, 150), radius: 136), pi, pi, false)
  ..lineTo(286, PinballGame.h + 4)
  ..close();

const _ink = Color(0xFF2B2233);

void _chromeRails(Canvas c, List<PinWall> walls, Color dark) {
  for (final w in walls) {
    if (w.k > 0) continue;
    final a = Offset(w.x1, w.y1), b = Offset(w.x2, w.y2);
    c.drawLine(a, b, _line(dark, 10));
    c.drawLine(a, b, _line(const Color(0xFF7C86A2), 7.5));
    c.drawLine(a, b, _line(const Color(0xFFDDE4F4), 5));
    c.drawLine(a - const Offset(1.4, 1.4), b - const Offset(1.4, 1.4), _line(Colors.white, 1.6));
  }
}

void _sling(Canvas c, List<Offset> pts, List<Color> fill, Color edge) {
  final p = Path()
    ..moveTo(pts[0].dx, pts[0].dy)
    ..lineTo(pts[1].dx, pts[1].dy)
    ..lineTo(pts[2].dx, pts[2].dy)
    ..close();
  c.drawPath(p, _fill(fill[0], shader: _lin(pts[0], Offset(pts[1].dx, pts[2].dy), fill)));
  c.drawPath(p, _line(edge, 3));
  c.drawLine(pts[0], pts[1], _line(Colors.white.withValues(alpha: .7), 1.6));
}

/// Il tavolo del flipper: sfondo fisso (disegnato una volta sola e tenuto in memoria) più
/// paraurti, fermate, lettere, palette e palla che si muovono.
class PinballPainter extends CustomPainter {
  final PinballGame game;
  final PinTheme theme;
  final double now; // secondi, per le luci che si rincorrono
  final bool hint; // aiuto con video: la paletta giusta si illumina
  final double shake; // scossone dello schermo (0 = fermo)
  final double? width; // larghezza virtuale usata per lo scossone
  PinballPainter(this.game, this.theme, this.now, {this.hint = false, this.shake = 0, this.width});

  static final Map<PinTheme, ui.Picture> _bg = {};

  static ui.Picture _background(PinTheme t, List<PinWall> walls) => _bg.putIfAbsent(t, () {
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        t == PinTheme.neon ? _bgNeon(c, walls) : _bgDay(c, walls);
        return rec.endRecording();
      });

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / PinballGame.w;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(k);
    if (shake > 0) {
      final r = Random((now * 60).floor());
      canvas.translate((r.nextDouble() - .5) * shake * 1.6, (r.nextDouble() - .5) * shake * 1.6);
    }
    canvas.drawPicture(_background(theme, game.walls));
    final neon = theme == PinTheme.neon;
    if (neon) _inserts(canvas);
    for (final l in game.letters) {
      _letter(canvas, l, neon);
    }
    for (final s in game.stops) {
      _stop(canvas, s, neon);
    }
    for (final b in game.bumpers) {
      _bumper(canvas, b, neon);
    }
    // molla
    final comp = game.inLane ? min(1.0, game.laneT / 1.1) * 5 : 0.0;
    canvas.drawRect(Rect.fromLTWH(266, 484 + comp, 16, 6), _fill(neon ? _c(0xFF3FC0) : _c(0xD63A2F)));
    for (var i = 0; i < 5; i++) {
      canvas.drawLine(Offset(268, 492 + i * 1.4), Offset(280, 492 + i * 1.4), _line(_c(0xC8CEDA), 2));
    }
    for (final f in game.flippers) {
      _flipper(canvas, f, neon);
    }
    _ball(canvas, neon);
    canvas.restore();
  }

  void _inserts(Canvas c) {
    const pts = [
      Offset(48, 190), Offset(44, 215), Offset(44, 240), Offset(48, 265),
      Offset(228, 190), Offset(232, 215), Offset(232, 240), Offset(228, 265)
    ];
    for (var i = 0; i < pts.length; i++) {
      final v = .25 + .75 * max(0.0, sin(now * 3.8 - i * .7));
      final o = pts[i];
      final p = Path()
        ..moveTo(o.dx, o.dy - 7)
        ..lineTo(o.dx + 6, o.dy + 4)
        ..lineTo(o.dx, o.dy + 1)
        ..lineTo(o.dx - 6, o.dy + 4)
        ..close();
      c.drawPath(p, _fill(_c(0xFF3FC0, .5 * v), blur: 5));
      c.drawPath(p, _fill(Color.fromARGB(255, 255, (63 + 120 * v).round(), 192).withValues(alpha: .35 + .65 * v)));
    }
  }

  void _letter(Canvas c, PinLetter l, bool neon) {
    final o = Offset(l.x, l.y);
    if (l.lit) c.drawCircle(o, 11, _fill(neon ? _c(0xFF3FC0) : _c(0xFF6A5C), blur: 8));
    c.drawCircle(o, 11, _fill(neon ? (l.lit ? _c(0xFF3FC0) : _c(0x1C1646)) : (l.lit ? _c(0xD63A2F) : _c(0xFFF4D6))));
    c.drawCircle(o, 11, _line(neon ? (l.lit ? Colors.white : _c(0x5EE7FF)) : _ink, 2.5));
    _text(c, l.c, o, 12, neon ? (l.lit ? Colors.white : _c(0x5EE7FF)) : (l.lit ? Colors.white : _ink));
  }

  void _stop(Canvas c, PinStop s, bool neon) {
    final r = s.r + s.p * 4, o = Offset(s.x, s.y);
    c.drawOval(Rect.fromCenter(center: o + const Offset(2, 3), width: r * 2, height: r * 1.8), _fill(Colors.black.withValues(alpha: .3)));
    if (s.lit) c.drawCircle(o, r, _fill(neon ? _c(0xFFB84D) : _c(0xFFC93C), blur: 7));
    c.drawCircle(
        o,
        r,
        neon
            ? (s.lit
                ? _fill(_c(0xFFB84D), shader: _rad(o - const Offset(2, 2), r * 1.2, [Colors.white, _c(0xFFB84D)]))
                : _fill(_c(0x1C1646)))
            : _fill(s.lit ? _c(0xD63A2F) : _c(0xFFE7A3)));
    c.drawCircle(o, r, _line(neon ? _c(0xFFB84D) : _ink, 2.5));
    _text(c, 'P', o, 11, neon ? (s.lit ? _c(0x2B1766) : _c(0xFFB84D)) : (s.lit ? Colors.white : _ink));
  }

  void _bumper(Canvas c, PinBumper b, bool neon) {
    final pr = b.r * (1 + b.p * .22), o = Offset(b.x, b.y);
    c.drawOval(Rect.fromCenter(center: o + const Offset(3, 5), width: pr * 2, height: pr * 1.8), _fill(Colors.black.withValues(alpha: .35)));
    if (b.p > .05) {
      c.drawCircle(o, b.r + (1 - b.p) * 24 + 6,
          _line(neon ? _c(0x5EE7FF, b.p) : Colors.white.withValues(alpha: b.p), 3));
    }
    if (neon) {
      if (b.p > .1) c.drawCircle(o, pr, _fill(_c(0x5EE7FF, b.p), blur: 12 * b.p));
      c.drawCircle(o, pr, _fill(_c(0x0B0A2E)));
      c.drawCircle(o, pr - 2.5, _line(_c(0x5EE7FF), 2));
      final hot = b.p > .3;
      c.drawCircle(
          o,
          pr * .68,
          _fill(_c(0x2F78FF),
              shader: _rad(o + const Offset(-3, -4), pr * .8,
                  [hot ? Colors.white : _c(0x9BC7FF), hot ? _c(0x8FF3FF) : _c(0x2F78FF), _c(0x0B2A8A)], [0, .45, 1])));
      c.drawCircle(o, pr * .28, _fill(Colors.white, shader: _rad(o, pr * .3, [Colors.white, _c(0xFF7AD9)])));
      c.drawOval(Rect.fromCenter(center: o + const Offset(-4, -6), width: 10, height: 5), _fill(Colors.white.withValues(alpha: .7)));
    } else {
      c.drawCircle(o, pr, _fill(_ink));
      c.drawCircle(o, pr, _line(Colors.black, 2.5));
      c.drawCircle(o, pr * .68, _fill(Colors.white, shader: _lin(o - Offset(0, pr), o + Offset(0, pr), [_c(0xF4F6FA), _c(0x9AA3B5)])));
      c.drawCircle(o, pr * .68, _line(_ink, 1.5));
      c.drawCircle(o, pr * .38, _fill(b.p > .3 ? _c(0xFFD23F) : _c(0xD63A2F)));
      c.drawCircle(o, pr * .38, _line(_ink, 1.5));
      for (var i = 0; i < 5; i++) {
        final a = i * pi * 2 / 5 - pi / 2;
        c.drawCircle(o + Offset(cos(a), sin(a)) * pr * .54, 1.5, _fill(Colors.white));
      }
      c.drawCircle(o + const Offset(-5, -6), 2.4, _fill(Colors.white.withValues(alpha: .5)));
    }
  }

  void _flipper(Canvas c, PinFlipper f, bool neon) {
    final t = f.tip, ang = atan2(t.y - f.py, t.x - f.px), r0 = 7.5, r1 = 4.8;
    final px = cos(ang + pi / 2), py = sin(ang + pi / 2);
    Path shape([double ox = 0, double oy = 0]) => Path()
      ..moveTo(f.px + px * r0 + ox, f.py + py * r0 + oy)
      ..lineTo(t.x + px * r1 + ox, t.y + py * r1 + oy)
      ..arcTo(Rect.fromCircle(center: Offset(t.x + ox, t.y + oy), radius: r1), ang + pi / 2, -pi, false)
      ..lineTo(f.px - px * r0 + ox, f.py - py * r0 + oy)
      ..arcTo(Rect.fromCircle(center: Offset(f.px + ox, f.py + oy), radius: r0), ang - pi / 2, -pi, false)
      ..close();
    final g = game;
    if (hint && !g.inLane && g.by > 380 && g.vy > 0 && (f.left ? g.bx < 138 : g.bx >= 138)) {
      c.drawPath(shape(), _fill(_c(0xFFD23F), blur: 9));
    }
    c.drawPath(shape(3, 4), _fill(Colors.black.withValues(alpha: .35)));
    final cs = neon ? [_c(0xFF8A5C), _c(0xE8392F), _c(0x8E1530)] : [_c(0x4B4057), _c(0x2B2233), _c(0x2B2233)];
    c.drawPath(shape(), _fill(cs[1], shader: _lin(Offset(f.px, f.py - 8), Offset(f.px, f.py + 8), cs, [0, .5, 1])));
    c.drawPath(shape(), _line(neon ? _c(0x2B0A25) : _ink, 2));
    c.drawLine(Offset(f.px - px * 3.5, f.py - py * 3.5), Offset(t.x - px * 2, t.y - py * 2), _line(Colors.white.withValues(alpha: .65), 1.8));
    c.drawCircle(Offset(f.px, f.py), 4.2, _fill(neon ? _c(0xDDE4F4) : _c(0xD63A2F)));
    c.drawCircle(Offset(f.px, f.py), 4.2, _line(neon ? _c(0x2B0A25) : _ink, 1.5));
    if (!neon) {
      c.drawCircle(Offset(t.x, t.y), 4.8, _fill(_c(0xD63A2F)));
      c.drawCircle(Offset(t.x, t.y), 4.8, _line(_ink, 1.5));
    }
  }

  void _ball(Canvas c, bool neon) {
    final g = game;
    if (!g.inLane) {
      for (var i = 0; i < g.trail.length; i++) {
        final q = i / g.trail.length, p = g.trail[i];
        c.drawCircle(Offset(p.x, p.y), PinballGame.r * q * .85,
            _fill(neon ? _c(0x5EE7FF, q * .4) : Colors.white.withValues(alpha: q * .45)));
      }
    }
    final o = Offset(g.bx, g.by);
    c.drawOval(Rect.fromCenter(center: o + const Offset(2.5, 4), width: 14, height: 12), _fill(Colors.black.withValues(alpha: .4)));
    c.drawCircle(
        o,
        PinballGame.r,
        _fill(Colors.grey,
            shader: _rad(o, PinballGame.r, [Colors.white, _c(0xE3E8F2), _c(0x8993A6), _c(0x3A4252)], [0, .35, .7, 1],
                o + const Offset(-2.6, -3))));
    c.drawCircle(o, PinballGame.r, _line(Colors.black.withValues(alpha: .5), 1));
    c.drawOval(Rect.fromCenter(center: o + const Offset(-2, -3), width: 4.8, height: 2.8), _fill(Colors.white.withValues(alpha: .95)));
  }

  @override
  bool shouldRepaint(covariant PinballPainter old) => true;
}

// ───────────────────────── sfondo "notte neon" ─────────────────────────
void _bgNeon(Canvas c, List<PinWall> walls) {
  const w = PinballGame.w, h = PinballGame.h;
  final rnd = Random(7);
  c.drawRect(const Rect.fromLTWH(0, 0, w, h), _fill(_c(0x05030F)));
  c.save();
  c.clipPath(_tablePath());
  c.drawRect(const Rect.fromLTWH(0, 0, w, h),
      _fill(Colors.black, shader: _lin(Offset.zero, const Offset(0, h), [_c(0x120A36), _c(0x2B1766), _c(0x4A2589)], [0, .45, 1])));
  c.drawRect(const Rect.fromLTWH(0, 0, w, h),
      _fill(Colors.black, shader: _rad(const Offset(138, 240), 210, [_c(0x8C6EFF, .5), _c(0x8C6EFF, 0)])));
  for (var i = 0; i < 70; i++) {
    c.drawCircle(Offset(20 + rnd.nextDouble() * 260, 10 + rnd.nextDouble() * 110), .4 + rnd.nextDouble(),
        _fill(Colors.white.withValues(alpha: .25 + rnd.nextDouble() * .6)));
  }
  // luna
  c.drawCircle(const Offset(222, 46), 13, _fill(_c(0xFFF3C4), blur: 10));
  c.drawCircle(const Offset(222, 46), 13, _fill(_c(0xFFF3C4)));
  c.drawCircle(const Offset(227, 42), 12, _fill(_c(0x2A1763)));
  // skyline di Tarragona: anfiteatro, cattedrale, mura
  final sky = _fill(_c(0x08051C));
  c.drawRect(const Rect.fromLTWH(14, 132, 272, 30), sky);
  c.drawRRect(RRect.fromRectAndCorners(const Rect.fromLTWH(28, 112, 92, 26), topLeft: const Radius.circular(12), topRight: const Radius.circular(12)), sky);
  c.drawRect(const Rect.fromLTWH(150, 92, 16, 46), sky);
  c.drawPath(Path()..moveTo(147, 92)..lineTo(158, 72)..lineTo(169, 92)..close(), sky);
  c.drawRect(const Rect.fromLTWH(176, 110, 26, 28), sky);
  c.drawRect(const Rect.fromLTWH(204, 102, 12, 36), sky);
  c.drawPath(Path()..moveTo(203, 102)..lineTo(210, 88)..lineTo(217, 102)..close(), sky);
  for (var x = 228.0; x < 286; x += 10) {
    c.drawRect(Rect.fromLTWH(x, 114, 6, 24), sky);
  }
  c.drawRect(const Rect.fromLTWH(228, 122, 58, 16), sky);
  final win = _fill(_c(0xFFC93C));
  for (var x = 34.0; x < 114; x += 11) {
    c.drawRRect(RRect.fromRectAndCorners(Rect.fromLTWH(x, 122, 5, 11), topLeft: const Radius.circular(2.5), topRight: const Radius.circular(2.5)), win);
  }
  for (final r in const [
    Rect.fromLTWH(156, 100, 3, 5), Rect.fromLTWH(156, 112, 3, 5), Rect.fromLTWH(181, 118, 3, 5),
    Rect.fromLTWH(208, 112, 3, 4), Rect.fromLTWH(234, 128, 3, 4), Rect.fromLTWH(256, 128, 3, 4)
  ]) {
    c.drawRect(r, win);
  }
  c.drawCircle(const Offset(158, 86), 2.4, _fill(_c(0xFF7AD9)));
  // mare: riflessi
  for (var i = 0; i < 9; i++) {
    c.drawOval(Rect.fromCenter(center: Offset(60 + rnd.nextDouble() * 180, 146.0 + i * 7), width: 56 + rnd.nextDouble() * 60, height: 3.2),
        _fill(i.isOdd ? _c(0x5EE7FF, .18) : _c(0xFF7AD9, .16)));
  }
  // neon
  _neon(c, _c(0x5EE7FF), 2.4, _arcPath(138, 226, 70, pi * 1.07, pi * 1.93), blur: 7);
  _neon(c, _c(0xFF3FC0), 2.4, _arcPath(138, 226, 70, pi * .07, pi * .93), blur: 7);
  _neon(c, _c(0xFFB84D), 2, Path()..moveTo(40, 300)..quadraticBezierTo(26, 230, 48, 170), blur: 5);
  _neon(c, _c(0xFFB84D), 2, Path()..moveTo(236, 300)..quadraticBezierTo(250, 230, 228, 170), blur: 5);
  // targa centrale
  final plate = RRect.fromRectAndRadius(const Rect.fromLTWH(76, 370, 124, 34), const Radius.circular(10));
  c.drawRRect(plate, _fill(_c(0x0B0620)));
  _neon(c, _c(0xFF3FC0), 2.4, Path()..addRRect(plate), blur: 6);
  _text(c, 'ERASBUS', const Offset(138, 384), 16, _c(0xE9FDFF), spacing: 1.5, shadows: [Shadow(color: _c(0x5EE7FF), blurRadius: 10)]);
  _text(c, 'TARRAGONA · REUS', const Offset(138, 397), 6.5, _c(0x9DB6FF), w: FontWeight.w700);
  // corsia di lancio
  c.drawRect(const Rect.fromLTWH(262, 70, 24, 460),
      _fill(Colors.black, shader: _lin(const Offset(262, 0), const Offset(286, 0), [_c(0x1A1536), _c(0x3A3366), _c(0x1A1536)], [0, .5, 1])));
  for (var y = 450.0; y > 90; y -= 30) {
    c.drawPath(
        Path()..moveTo(268, y)..lineTo(274, y - 8)..lineTo(280, y)..lineTo(277, y)..lineTo(274, y - 4)..lineTo(271, y)..close(),
        _fill(_c(0xFFB84D, .75)));
  }
  for (final s in const [(Offset(14, 413), Offset(74, 445)), (Offset(262, 413), Offset(202, 445))]) {
    _neon(c, _c(0xFFB84D), 2, Path()..moveTo(s.$1.dx, s.$1.dy)..lineTo(s.$2.dx, s.$2.dy), blur: 4);
  }
  _sling(c, const [Offset(28, 336), Offset(56, 392), Offset(28, 392)], [_c(0xFF6A6A), _c(0xB01F3A)], _c(0x2B0A25));
  _sling(c, const [Offset(248, 336), Offset(220, 392), Offset(248, 392)], [_c(0xFF6A6A), _c(0xB01F3A)], _c(0x2B0A25));
  // scarico: strisce di pericolo
  c.drawRect(const Rect.fromLTWH(14, 498, 272, 30), _fill(_c(0x07041A)));
  c.save();
  c.clipRect(const Rect.fromLTWH(14, 500, 248, 20));
  for (var x = 0.0; x < 290; x += 16) {
    c.drawPath(Path()..moveTo(x, 520)..lineTo(x + 8, 520)..lineTo(x + 16, 500)..lineTo(x + 8, 500)..close(), _fill(_c(0xFFB84D, .8)));
  }
  c.restore();
  c.restore();
  _chromeRails(c, walls, _c(0x05030F));
}

// ───────────────────────── sfondo "giorno a fumetto" ─────────────────────────
void _bgDay(Canvas c, List<PinWall> walls) {
  const w = PinballGame.w, h = PinballGame.h;
  c.drawRect(const Rect.fromLTWH(0, 0, w, h), _fill(_ink));
  c.save();
  c.clipPath(_tablePath());
  c.drawRect(const Rect.fromLTWH(0, 0, w, 160), _fill(Colors.black, shader: _lin(Offset.zero, const Offset(0, 150), [_c(0x5FC0FF), _c(0xD8F3FF)])));
  // sole
  c.save();
  c.translate(226, 48);
  for (var i = 0; i < 12; i++) {
    c.rotate(pi / 6);
    c.drawLine(const Offset(22, 0), const Offset(32, 0), _line(_c(0xFFEC96, .7), 3));
  }
  c.restore();
  c.drawCircle(const Offset(226, 48), 17, _fill(_c(0xFFE46B)));
  c.drawCircle(const Offset(226, 48), 17, _line(_ink, 2.5));
  // nuvole
  for (final (x, y, s) in const [(76.0, 44.0, 1.0), (150.0, 26.0, .8), (40.0, 92.0, .7)]) {
    final p = _fill(Colors.white);
    c.drawCircle(Offset(x, y), 12 * s, p);
    c.drawCircle(Offset(x + 13 * s, y + 3), 10 * s, p);
    c.drawCircle(Offset(x - 13 * s, y + 4), 9 * s, p);
    c.drawRect(Rect.fromLTWH(x - 13 * s, y + 3, 26 * s, 10 * s), p);
  }
  // mare
  c.drawRect(const Rect.fromLTWH(0, 120, w, 66), _fill(Colors.black, shader: _lin(const Offset(0, 120), const Offset(0, 185), [_c(0x38C0E6), _c(0x1C86B5)])));
  final wave = _line(Colors.white.withValues(alpha: .75), 2);
  for (var y = 130.0; y < 182; y += 14) {
    for (var x = (y % 28 == 0 ? 20.0 : 6.0); x < 300; x += 28) {
      c.drawPath(_arcPath(x, y, 6, pi, pi * 2), wave);
    }
  }
  c.drawLine(const Offset(0, 120), const Offset(w, 120), _line(_ink, 2.5));
  // anfiteatro romano
  final amph = RRect.fromRectAndCorners(const Rect.fromLTWH(30, 132, 110, 40),
      topLeft: const Radius.circular(22), topRight: const Radius.circular(22), bottomLeft: const Radius.circular(4), bottomRight: const Radius.circular(4));
  c.drawRRect(amph, _fill(Colors.black, shader: _lin(const Offset(0, 128), const Offset(0, 172), [_c(0xF6D9A4), _c(0xD9A867)])));
  c.drawRRect(amph, _line(_ink, 3));
  for (var i = 0; i < 6; i++) {
    c.drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTWH(40.0 + i * 17, 146, 11, 24), topLeft: const Radius.circular(5.5), topRight: const Radius.circular(5.5)),
        _fill(_c(0x7A4B28)));
  }
  final rim = RRect.fromRectAndRadius(const Rect.fromLTWH(44, 134, 82, 7), const Radius.circular(3));
  c.drawRRect(rim, _fill(_c(0xF6D9A4)));
  c.drawRRect(rim, _line(_ink, 2));
  // faro
  final tower = Path()..moveTo(200, 170)..lineTo(205, 128)..lineTo(221, 128)..lineTo(226, 170)..close();
  c.drawPath(tower, _fill(Colors.white));
  c.drawPath(tower, _line(_ink, 3));
  for (final y in const [138.0, 152.0]) {
    final d = (y - 138) * .1;
    c.drawPath(
        Path()..moveTo(203.4 - d, y)..lineTo(222.6 + d, y)..lineTo(223 + d, y + 8)..lineTo(203 - d, y + 8)..close(),
        _fill(_c(0xD63A2F)));
  }
  final lamp = RRect.fromRectAndRadius(const Rect.fromLTWH(205, 119, 16, 10), const Radius.circular(2));
  c.drawRRect(lamp, _fill(_c(0xFFE46B)));
  c.drawRRect(lamp, _line(_ink, 2.5));
  final roof = Path()..moveTo(203, 119)..lineTo(213, 108)..lineTo(223, 119)..close();
  c.drawPath(roof, _fill(_c(0xD63A2F)));
  c.drawPath(roof, _line(_ink, 2.5));
  // terra
  c.drawRect(const Rect.fromLTWH(0, 184, w, h), _fill(Colors.black, shader: _lin(const Offset(0, 186), const Offset(0, h), [_c(0xFFE79B), _c(0xFFC93C)])));
  c.drawLine(const Offset(0, 185), const Offset(w, 185), _line(_ink, 3));
  for (var x = -200.0; x < 400; x += 24) {
    c.drawLine(Offset(x, 186), Offset(x + 240, h), _line(_c(0xB2400F, .12), 1));
  }
  // erba e palme
  for (final x in const [32.0, 248.0]) {
    const y = 262.0;
    final lawn = Rect.fromCenter(center: const Offset(0, y + 20).translate(x, 0), width: 52, height: 68);
    c.drawOval(lawn, _fill(_c(0x7ED957)));
    c.drawOval(lawn, _line(_ink, 2.5));
    c.drawRect(Rect.fromLTWH(x - 2, y - 8, 5, 30), _fill(_c(0x8A5A2B)));
    c.drawRect(Rect.fromLTWH(x - 2, y - 8, 5, 30), _line(_ink, 2));
    for (var a = 0; a < 6; a++) {
      final r = a * pi / 3 - pi / 2;
      c.save();
      c.translate(x + cos(r) * 10, y - 10 + sin(r) * 7);
      c.rotate(r);
      final leaf = Rect.fromCenter(center: Offset.zero, width: 22, height: 8);
      c.drawOval(leaf, _fill(_c(0x3BAA3B)));
      c.drawOval(leaf, _line(_ink, 2));
      c.restore();
    }
  }
  // rotonda
  const rc = Offset(138, 226);
  c.drawCircle(rc, 70, _fill(_c(0x4A4655)));
  c.drawCircle(rc, 70, _line(_ink, 2.5));
  c.drawCircle(rc, 46, _fill(_c(0xFFE79B)));
  c.drawCircle(rc, 46, _line(_ink, 2.5));
  for (var i = 0; i < 18; i++) {
    final a = i * pi / 9;
    c.drawPath(_arcPath(138, 226, 58, a, a + .33), _line(_c(0xFFC93C), 3));
  }
  // targa livrea
  final plate = RRect.fromRectAndRadius(const Rect.fromLTWH(70, 368, 136, 40), const Radius.circular(12));
  c.drawRRect(plate, _fill(_c(0xD63A2F)));
  c.drawRRect(plate, _line(_ink, 3));
  c.drawRect(const Rect.fromLTWH(72, 386, 132, 5), _fill(Colors.white));
  _text(c, 'ERASBUS', const Offset(138, 377), 16, _c(0xFFE7A3), spacing: 1);
  c.drawRect(const Rect.fromLTWH(72, 393, 132, 3), _fill(Colors.white));
  // corsia di lancio: strada
  c.drawRect(const Rect.fromLTWH(262, 70, 24, 460), _fill(_c(0x4A4655)));
  for (var y = 100.0; y < 500; y += 32) {
    c.drawRect(Rect.fromLTWH(273, y, 3, 16), _fill(_c(0xFFC93C)));
  }
  // guide a righe livrea
  for (final s in const [(Offset(14, 412), Offset(74, 444)), (Offset(262, 412), Offset(202, 444))]) {
    c.drawLine(s.$1, s.$2, _line(_ink, 18));
    c.drawLine(s.$1, s.$2, _line(_c(0xD63A2F), 13));
    c.drawLine(s.$1, s.$2, _line(Colors.white, 3.5));
  }
  _sling(c, const [Offset(28, 336), Offset(56, 392), Offset(28, 392)], [_c(0xFF8F6B), _c(0xD63A2F)], _ink);
  _sling(c, const [Offset(248, 336), Offset(220, 392), Offset(248, 392)], [_c(0xFF8F6B), _c(0xD63A2F)], _ink);
  // scarico: strada
  c.drawRect(const Rect.fromLTWH(14, 498, 272, 30), _fill(_c(0x3A3640)));
  for (var x = 20.0; x < 262; x += 34) {
    c.drawRect(Rect.fromLTWH(x, 510, 20, 3), _fill(_c(0xFFC93C)));
  }
  c.restore();
  // bordi del tavolo a fumetto
  for (final wl in walls) {
    if (wl.k > 0) continue;
    c.drawLine(Offset(wl.x1, wl.y1), Offset(wl.x2, wl.y2), _line(_ink, 8));
    c.drawLine(Offset(wl.x1 - .8, wl.y1 - .8), Offset(wl.x2 - .8, wl.y2 - .8), _line(_c(0xFFE7A3), 3.2));
  }
}
