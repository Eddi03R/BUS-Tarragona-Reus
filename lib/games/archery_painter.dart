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

/// Scena del tiro con l'arco: anfiteatro romano di Tarragona al tramonto, mare,
/// palme, bersaglio su treppiede e l'arco intero in basso. Spazio virtuale 300 × 440.
class ArcheryPainter extends CustomPainter {
  static const vw = 300.0, vh = 440.0;
  static const targetC = Offset(150, 186), targetR = 36.0;
  static const nock = Offset(149, 318); // punta della freccia incoccata

  final Offset? aim; // dove arriverebbe la freccia senza vento (normalizzato), null = non si mira
  final Offset? hint; // punto giallo dell'aiuto
  final List<(Offset, int)> stuck; // freccia, chi (0 tu, 1 telefono)
  final (Offset, double, int)? flying;
  final String? popup;
  ArcheryPainter({this.aim, this.hint, this.stuck = const [], this.flying, this.popup});

  static const who = [Color(0xFFE0453A), Color(0xFF1679B8)];
  static Offset toScene(Offset p) => targetC + p * targetR;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / vw;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(k);
    final p = Paint();
    // cielo, sole, mare
    canvas.drawRect(
        const Rect.fromLTWH(0, 0, vw, 172),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFF9F6E), Color(0xFFFFD08A), Color(0xFFFFF0C8)],
          ).createShader(const Rect.fromLTWH(0, 0, vw, 172)));
    canvas.drawCircle(const Offset(222, 150), 30, p..color = const Color(0xFFFFF3CF));
    canvas.drawRect(const Rect.fromLTWH(0, 160, vw, 34), p..color = const Color(0xFF3486BF));
    p.color = const Color(0xBFFFE3A8);
    for (final (x, y, w) in const [(196.0, 166.0, 52.0), (206.0, 173.0, 34.0), (214.0, 180.0, 18.0)]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, 2), const Radius.circular(1)), p);
    }
    // anfiteatro: gradinate con le arcate
    canvas.drawPath(
        Path()
          ..moveTo(-10, 182)
          ..quadraticBezierTo(50, 128, 128, 144)
          ..lineTo(128, 200)
          ..lineTo(-10, 200)
          ..close(),
        p..color = const Color(0xFFDCA56B));
    canvas.drawPath(
        Path()
          ..moveTo(-10, 200)
          ..quadraticBezierTo(60, 140, 160, 164)
          ..lineTo(160, 200)
          ..close(),
        p..color = const Color(0xFFC98F5A));
    p.color = const Color(0xFF8A5634);
    for (var i = 0; i < 8; i++) {
      final x = 4 + i * 18.0, y = 170 - i * 2.4;
      canvas.drawRRect(
          RRect.fromRectAndCorners(Rect.fromLTWH(x, y, 10, 15), topLeft: const Radius.circular(5), topRight: const Radius.circular(5)), p);
    }
    // palme
    for (final (x, y, s) in const [(246.0, 198.0, 1.0), (276.0, 200.0, .8), (178.0, 198.0, .7)]) {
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
    // arena di sabbia con i segni della distanza
    canvas.drawRect(
        const Rect.fromLTWH(0, 196, vw, vh - 196),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFE8B878), Color(0xFFF4D29C)],
          ).createShader(const Rect.fromLTWH(0, 196, vw, vh - 196)));
    p.color = const Color(0x8CFFFFFF);
    for (final (y, s) in const [(246.0, .6), (286.0, .9), (344.0, 1.3), (412.0, 1.8)]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(150 - 30 * s, y, 60 * s, 3 * s), Radius.circular(1.5 * s)), p);
    }
    // bersaglio: treppiede, paglia, faccia
    final wood = Paint()
      ..color = const Color(0xFF6B3F24)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(Rect.fromCenter(center: targetC + const Offset(0, 62), width: 70, height: 9), p..color = const Color(0x26000000));
    canvas.drawLine(targetC + const Offset(-18, 10), targetC + const Offset(-29, 60), wood);
    canvas.drawLine(targetC + const Offset(18, 10), targetC + const Offset(29, 60), wood);
    canvas.drawLine(targetC + const Offset(0, 10), targetC + const Offset(0, 62), wood);
    canvas.drawCircle(targetC, targetR * 1.2, p..color = const Color(0xFFE9C35A));
    canvas.drawCircle(targetC, targetR * 1.2, Paint()
      ..color = const Color(0xFF9C7A2A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5);
    paintArcheryFace(canvas, targetC, targetR);
    for (final (pt, w) in stuck) {
      paintStuckArrow(canvas, toScene(pt), 14, who[w]);
    }

    // traiettoria prevista a puntini verso il punto d'impatto
    if (aim != null) {
      final end = toScene(aim!);
      final ctrl = Offset((nock.dx + end.dx) / 2 - 12, (nock.dy + end.dy) / 2 - 30);
      final dot = Paint()..color = Colors.white;
      for (var i = 1; i < 14; i++) {
        final t = i / 14;
        final q = Offset.lerp(Offset.lerp(nock, ctrl, t)!, Offset.lerp(ctrl, end, t)!, t)!;
        canvas.drawCircle(q, 1.8, dot);
      }
      canvas.drawCircle(end, 6, Paint()..color = const Color(0x59FFFFFF));
      canvas.drawCircle(end, 6, Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
    }
    if (hint != null) {
      final h = toScene(hint!);
      canvas.drawCircle(h, 4.5, p..color = const Color(0xFFFFE14D));
      canvas.drawCircle(h, 4.5, Paint()
        ..color = const Color(0xFF2B2233)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5);
    }

    // arco intero, un po' inclinato
    canvas.save();
    canvas.translate(150, 352);
    canvas.rotate(-.14);
    canvas.scale(.8);
    final limbUp = Path()
      ..moveTo(0, -18)
      ..cubicTo(-24, -40, -28, -65, -12, -86)
      ..cubicTo(-8, -91, -3, -93, 1, -95);
    final limbDown = Path()
      ..moveTo(0, 18)
      ..cubicTo(-24, 40, -28, 65, -12, 86)
      ..cubicTo(-8, 91, -3, 93, 1, 95);
    final outline = Paint()
      ..color = const Color(0xFF2B1B14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round;
    final green = Paint()
      ..color = const Color(0xFF3F8F6A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;
    for (final l in [limbUp, limbDown]) {
      canvas.drawPath(l, outline);
      canvas.drawPath(l, green);
    }
    canvas.drawLine(const Offset(1, -95), const Offset(1, 95), Paint()
      ..color = const Color(0xE6FFFFFF)
      ..strokeWidth = 1.5);
    final riser = RRect.fromRectAndRadius(const Rect.fromLTWH(-12, -26, 22, 52), const Radius.circular(9));
    canvas.drawRRect(riser, p..color = const Color(0xFF7B4A2C));
    canvas.drawRRect(riser, Paint()
      ..color = const Color(0xFF2B1B14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-7, -10, 12, 20), const Radius.circular(5)),
        p..color = const Color(0xFFA96A40));
    canvas.restore();

    // freccia incoccata (sparisce mentre vola)
    if (flying == null) {
      _arrow(canvas, const Offset(154, 438), nock, 5, who[0]);
    } else {
      final (pt, t, w) = flying!;
      final end = toScene(pt);
      final e = 1 - (1 - t) * (1 - t);
      final tip = Offset.lerp(nock, end, e)! - Offset(0, sin(t * pi) * 18);
      final len = 120 * (1 - e) + 10;
      final dir = (tip - Offset.lerp(const Offset(154, 438), end, e)!);
      final back = tip - dir / dir.distance * len;
      _arrow(canvas, back, tip, 5 - 3.5 * e, who[w]);
    }

    if (popup != null) {
      final tp = TextPainter(
        text: TextSpan(
            text: popup,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white, shadows: [
              Shadow(color: Color(0xAA000000), blurRadius: 4, offset: Offset(0, 1)),
            ])),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, targetC + Offset(targetR + 14, -targetR) - Offset(0, tp.height / 2));
    }
    canvas.restore();
  }

  void _arrow(Canvas c, Offset from, Offset tip, double w, Color fletch) {
    c.drawLine(from, tip, Paint()
      ..color = const Color(0xFF2B1B14)
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round);
    c.drawLine(from, tip, Paint()
      ..color = const Color(0xFFD9D2C7)
      ..strokeWidth = w * .5
      ..strokeCap = StrokeCap.round);
    final d = (tip - from) / (tip - from).distance;
    final n = Offset(-d.dy, d.dx);
    c.drawPath(
        Path()
          ..moveTo(tip.dx + d.dx * w * 2.2, tip.dy + d.dy * w * 2.2)
          ..lineTo(tip.dx + n.dx * w, tip.dy + n.dy * w)
          ..lineTo(tip.dx - n.dx * w, tip.dy - n.dy * w)
          ..close(),
        Paint()..color = const Color(0xFF8F97A3));
    final f = from + d * w * 2;
    c.drawPath(
        Path()
          ..moveTo(f.dx + n.dx * w * 1.6, f.dy + n.dy * w * 1.6)
          ..lineTo(f.dx + d.dx * w * 3, f.dy + d.dy * w * 3)
          ..lineTo(f.dx - n.dx * w * 1.6, f.dy - n.dy * w * 1.6)
          ..close(),
        Paint()..color = fletch);
  }

  @override
  bool shouldRepaint(covariant ArcheryPainter old) => true;
}
