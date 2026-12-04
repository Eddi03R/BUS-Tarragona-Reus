import 'dart:math';
import 'package:flutter/material.dart';

/// Faccia del bersaglio da gara (bianco, nero, blu, rosso, oro) di raggio [r].
void paintArcheryFace(Canvas c, Offset center, double r) {
  const rings = [Color(0xFFF4F1E8), Color(0xFF2B2B33), Color(0xFF2E8CCF), Color(0xFFE0453A), Color(0xFFFFD23F)];
  final line = Paint()
    ..color = const Color(0x553B2A1A)
    ..style = PaintingStyle.stroke
    ..strokeWidth = r * .012;
  for (var i = 0; i < 10; i++) {
    final rr = r * (1 - i / 10);
    c.drawCircle(center, rr, Paint()..color = rings[i ~/ 2]);
    c.drawCircle(center, rr, line);
  }
}

/// Freccia piantata: asta corta verso chi guarda e impennaggio colorato.
void paintStuckArrow(Canvas c, Offset at, double s, Color color) {
  final tail = at + Offset(s * .35, s * .45);
  c.drawLine(at, tail, Paint()
    ..color = const Color(0xFF3B2A1A)
    ..strokeWidth = s * .09
    ..strokeCap = StrokeCap.round);
  c.drawPath(
      Path()
        ..moveTo(tail.dx, tail.dy)
        ..lineTo(tail.dx + s * .28, tail.dy + s * .05)
        ..lineTo(tail.dx + s * .05, tail.dy + s * .28)
        ..close(),
      Paint()..color = color);
}

/// Scena del tiro con l'arco in prima persona: anfiteatro romano di Tarragona al tramonto,
/// bersaglio su treppiede e, in primo piano, l'arco olimpico visto da chi tira, con la corda a
/// "V" che si tende verso il mento. Spazio virtuale 300 × 540.
class ArcheryPainter extends CustomPainter {
  static const vw = 300.0, vh = 540.0;
  static const targetC = Offset(150, 190), targetR = 36.0;
  // l'arco è disegnato in uno spazio 300 × 620 e ridotto per stare in basso
  static const _bs = .86, _bx = 21.0, _by = 11.0;
  static Offset _b(double x, double y) => Offset(x * _bs + _bx, y * _bs + _by);
  /// Punta della freccia incoccata (da dove parte il volo).
  static final Offset nockTip = _b(150, 332);

  final double tension; // 0 = arco a riposo, 1 = teso al massimo
  final double vib; // vibrazione della corda dopo il rilascio (1 → 0)
  final bool showArrow; // la freccia incoccata (nascosta mentre vola)
  final Offset? aim; // mirino sul bersaglio (normalizzato), null = non si mira
  final Offset? hint; // punto giallo dell'aiuto
  final List<(Offset, int)> stuck; // freccia, chi (0 tu, 1 telefono)
  final (Offset, double, int)? flying;
  ArcheryPainter({
    this.tension = 0,
    this.vib = 0,
    this.showArrow = true,
    this.aim,
    this.hint,
    this.stuck = const [],
    this.flying,
  });

  static const who = [Color(0xFFE0453A), Color(0xFF1679B8)];
  static Offset toScene(Offset p) => targetC + p * targetR;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / vw;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(k);
    _scene(canvas);
    for (final (pt, w) in stuck) {
      paintStuckArrow(canvas, toScene(pt), 14, who[w]);
    }
    if (aim != null) _reticle(canvas, toScene(aim!));
    if (hint != null) {
      final h = toScene(hint!);
      canvas.drawCircle(h, 4.5, Paint()..color = const Color(0xFFFFE14D));
      canvas.drawCircle(h, 4.5, Paint()
        ..color = const Color(0xFF2B2233)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5);
    }
    _bow(canvas);
    if (flying != null) _flyingArrow(canvas);
    _powerBar(canvas);
    canvas.restore();
  }

  void _scene(Canvas canvas) {
    final p = Paint();
    canvas.drawRect(
        const Rect.fromLTWH(0, 0, vw, 172),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFF9F6E), Color(0xFFFFD08A), Color(0xFFFFF0C8)],
          ).createShader(const Rect.fromLTWH(0, 0, vw, 172)));
    canvas.drawCircle(const Offset(226, 150), 30, p..color = const Color(0xFFFFF3CF));
    canvas.drawRect(const Rect.fromLTWH(0, 160, vw, 34), p..color = const Color(0xFF3486BF));
    p.color = const Color(0xBFFFE3A8);
    for (final (x, y, w) in const [(196.0, 166.0, 52.0), (206.0, 173.0, 34.0), (214.0, 180.0, 18.0)]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, 2), const Radius.circular(1)), p);
    }
    // anfiteatro: gradinate con le arcate
    canvas.drawPath(
        Path()
          ..moveTo(-10, 200)
          ..quadraticBezierTo(60, 128, 128, 148)
          ..lineTo(128, 200)
          ..close(),
        p..color = const Color(0xFFDCA56B));
    canvas.drawPath(
        Path()
          ..moveTo(-10, 200)
          ..quadraticBezierTo(60, 140, 160, 166)
          ..lineTo(160, 200)
          ..close(),
        p..color = const Color(0xFFC98F5A));
    p.color = const Color(0xFF8A5634);
    for (var i = 0; i < 7; i++) {
      final x = 6 + i * 18.0, y = 176 - i * 2.0;
      canvas.drawRRect(
          RRect.fromRectAndCorners(Rect.fromLTWH(x, y - 4, 10, 18), topLeft: const Radius.circular(5), topRight: const Radius.circular(5)), p);
    }
    // palme
    for (final (x, y, s) in const [(250.0, 200.0, 1.0), (280.0, 202.0, .8), (182.0, 200.0, .7)]) {
      final top = Offset(x - 2 * s, y - 60 * s);
      canvas.drawPath(
          Path()
            ..moveTo(x, y)
            ..quadraticBezierTo(x + 4 * s, y - 30 * s, top.dx, top.dy),
          Paint()
            ..color = const Color(0xFF6B4A2E)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4 * s);
      final leaf = Paint()
        ..color = const Color(0xFF2F7D4F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 * s
        ..strokeCap = StrokeCap.round;
      for (var a = 0; a < 6; a++) {
        final r = a * 1.05 - .2;
        canvas.drawPath(
            Path()
              ..moveTo(top.dx, top.dy)
              ..quadraticBezierTo(top.dx + cos(r) * 14 * s, top.dy - 10 * s, top.dx + cos(r) * 24 * s, top.dy + sin(r) * 8 * s + 6 * s),
            leaf);
      }
    }
    // sabbia con i segni della distanza
    canvas.drawRect(
        const Rect.fromLTWH(0, 194, vw, vh - 194),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFE8B878), Color(0xFFF4D29C)],
          ).createShader(const Rect.fromLTWH(0, 194, vw, vh - 194)));
    p.color = const Color(0x80FFFFFF);
    for (final (y, w, h) in const [(262.0, 60.0, 3.0), (300.0, 84.0, 4.0)]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(150 - w / 2, y, w, h), Radius.circular(h / 2)), p);
    }
    // bersaglio su treppiede
    final wood = Paint()
      ..color = const Color(0xFF6B3F24)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(Rect.fromCenter(center: targetC + const Offset(0, 60), width: 60, height: 8), p..color = const Color(0x26000000));
    canvas.drawLine(targetC + const Offset(-14, 12), targetC + const Offset(-24, 58), wood);
    canvas.drawLine(targetC + const Offset(14, 12), targetC + const Offset(24, 58), wood);
    canvas.drawLine(targetC + const Offset(0, 12), targetC + const Offset(0, 60), wood);
    canvas.drawCircle(targetC, targetR * 1.2, p..color = const Color(0xFFE9C35A));
    canvas.drawCircle(targetC, targetR * 1.2, Paint()
      ..color = const Color(0xFF9C7A2A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5);
    paintArcheryFace(canvas, targetC, targetR);
  }

  /// Mirino sul bersaglio: anello giallo con puntino rosso.
  void _reticle(Canvas c, Offset at) {
    c.drawCircle(at, 11, Paint()..color = const Color(0x33FFE14D));
    c.drawCircle(at, 11, Paint()
      ..color = const Color(0xFFFFE14D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6);
    c.drawCircle(at, 2.2, Paint()..color = const Color(0xFFE0453A));
  }

  /// Arco olimpico visto da dietro: impugnatura rossa e nera, flettenti con le punte ricurve,
  /// stabilizzatore verso il bersaglio e corda a "V" fino alla cocca.
  void _bow(Canvas c) {
    final p = tension.clamp(0.0, 1.0);
    final nock = Offset(150 + 48 * p, 425 + 123 * p);
    final wob = vib > 0 ? sin(vib * 40) * vib * 4 : 0.0;
    c.save();
    c.translate(_bx, _by);
    c.scale(_bs);
    const dark = Color(0xFF111111), limb = Color(0xFF26262C), red = Color(0xFFE0453A);
    Paint stroke(Color col, double w) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    // flettenti (si flettono un po' quando la corda è tesa)
    final bend = p * 9;
    final up = Path()
      ..moveTo(128, 401)
      ..cubicTo(100, 360, 100 - bend, 300, 152, 246);
    final lo = Path()
      ..moveTo(128, 449)
      ..cubicTo(100, 490, 100 - bend, 550, 152, 604);
    for (final l in [up, lo]) {
      c.drawPath(l, stroke(dark, 15));
      c.drawPath(l, stroke(limb, 9));
    }
    c.drawPath(Path()..moveTo(152, 246)..relativeQuadraticBezierTo(8, -4, 12, 4), stroke(red, 7));
    c.drawPath(Path()..moveTo(152, 604)..relativeQuadraticBezierTo(8, 4, 12, -4), stroke(red, 7));
    // stabilizzatore
    c.drawLine(const Offset(118, 452), const Offset(96, 300), stroke(const Color(0xFF222222), 5));
    final w = Rect.fromCenter(center: const Offset(95, 296), width: 12, height: 18);
    c.drawOval(w, Paint()..color = red);
    c.drawOval(w, stroke(const Color(0xFF222222), 2));
    // impugnatura
    final grip = RRect.fromRectAndRadius(const Rect.fromLTWH(110, 382, 32, 86), const Radius.circular(12));
    c.drawRRect(grip, Paint()..color = limb);
    c.drawRRect(grip, stroke(dark, 3));
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(110, 408, 32, 34), const Radius.circular(6)), Paint()..color = red);
    // corda a V
    c.drawPath(
        Path()
          ..moveTo(152, 246)
          ..lineTo(nock.dx + wob, nock.dy)
          ..lineTo(152, 604),
        stroke(Colors.white, 1.8)..strokeJoin = StrokeJoin.round);
    // freccia incoccata: spessa vicino (cocca), sottile lontano (punta)
    if (showArrow) {
      const tp = Offset(150, 332);
      final d = tp - nock, len = d.distance, u = d / len, nr = Offset(-u.dy, u.dx);
      Offset q(Offset a, double off) => a + nr * off;
      c.drawPath(
          Path()
            ..moveTo(q(nock, 4.2).dx, q(nock, 4.2).dy)
            ..lineTo(q(tp, 1.1).dx, q(tp, 1.1).dy)
            ..lineTo(q(tp, -1.1).dx, q(tp, -1.1).dy)
            ..lineTo(q(nock, -4.2).dx, q(nock, -4.2).dy)
            ..close(),
          Paint()..color = const Color(0xFFD9D2C7));
      final f0 = nock + u * 2, f1 = nock + u * 26, f2 = nock + u * 14;
      for (final side in [1.0, -1.0]) {
        c.drawPath(
            Path()
              ..moveTo(q(f0, 4.2 * side).dx, q(f0, 4.2 * side).dy)
              ..lineTo(q(f2, 15 * side).dx, q(f2, 15 * side).dy)
              ..lineTo(q(f1, 3.8 * side).dx, q(f1, 3.8 * side).dy)
              ..close(),
            Paint()..color = side > 0 ? red : const Color(0xFFFF8A7A));
      }
      final head = tp + u * 7;
      c.drawPath(
          Path()
            ..moveTo(head.dx, head.dy)
            ..lineTo(q(tp, 2.6).dx, q(tp, 2.6).dy)
            ..lineTo(q(tp, -2.6).dx, q(tp, -2.6).dy)
            ..close(),
          Paint()..color = const Color(0xFF8F97A3));
    }
    c.restore();
  }

  void _flyingArrow(Canvas c) {
    final (pt, t, w) = flying!;
    final end = toScene(pt);
    final e = 1 - (1 - t) * (1 - t);
    final x = nockTip.dx + (end.dx - nockTip.dx) * e;
    final y = nockTip.dy + (end.dy - nockTip.dy) * e - sin(t * pi) * 22;
    final len = 46 * (1 - e) + 10;
    final width = 3.4 - 2.0 * e;
    final tip = Offset(x, y), tail = Offset(x - (end.dx - nockTip.dx) * .03, y + len);
    c.drawLine(tail, tip, Paint()
      ..color = const Color(0xFF2B1B14)
      ..strokeWidth = width + 1.6
      ..strokeCap = StrokeCap.round);
    c.drawLine(tail, tip, Paint()
      ..color = const Color(0xFFD9D2C7)
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round);
    c.drawCircle(tail, width * 1.5, Paint()..color = who[w]);
  }

  /// Barra della tensione a sinistra: si riempie mentre tieni premuto.
  void _powerBar(Canvas c) {
    if (aim == null) return;
    final p = tension.clamp(0.0, 1.0);
    const r = Rect.fromLTWH(14, vh - 168, 12, 150);
    c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)), Paint()..color = const Color(0x59000000));
    if (p > 0) {
      final h = r.height * p;
      c.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(r.left, r.bottom - h, r.width, h), const Radius.circular(6)),
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Color(0xFFFF5A4E), Color(0xFFFFE14D)],
            ).createShader(r));
    }
  }

  @override
  bool shouldRepaint(covariant ArcheryPainter old) => true;
}
