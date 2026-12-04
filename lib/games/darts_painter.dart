import 'dart:math';
import 'package:flutter/material.dart';
import 'logic/darts_logic.dart';

/// Bersaglio delle freccette con centro [c] e bordo del doppio a raggio [r]
/// (i numeri stanno fuori, fino a circa 1,25 r). [highlight] = settore consigliato.
void paintDartboard(Canvas c, Offset center, double r, {DartTarget? highlight, bool numbers = true}) {
  final p = Paint();
  c.drawCircle(center, r * (numbers ? 1.27 : 1.12), p..color = const Color(0xFF151515));
  Path ring(double r1, double r2, double a1, double a2) => Path()
    ..addArc(Rect.fromCircle(center: center, radius: r2), a1, a2 - a1)
    ..arcTo(Rect.fromCircle(center: center, radius: r1), a2, a1 - a2, false)
    ..close();
  const bands = [
    (DartsGame.rOuterBull, DartsGame.rTripleIn, 1),
    (DartsGame.rTripleIn, DartsGame.rTripleOut, 3),
    (DartsGame.rTripleOut, DartsGame.rDoubleIn, 1),
    (DartsGame.rDoubleIn, 1.0, 2),
  ];
  for (var i = 0; i < 20; i++) {
    final n = DartsGame.numbers[i];
    // 0 rad = destra in Canvas: il 20 sta in alto (-90°)
    final a1 = (i * 18 - 9 - 90) * pi / 180, a2 = (i * 18 + 9 - 90) * pi / 180;
    final dark = i.isEven;
    for (final (b1, b2, m) in bands) {
      final hot = highlight != null && highlight.value == n && highlight.mult == m;
      p.color = hot
          ? const Color(0xFFFFD23F)
          : m == 1
              ? (dark ? const Color(0xFF1B1B1B) : const Color(0xFFF6EFDC))
              : (dark ? const Color(0xFFE23B45) : const Color(0xFF1D9A4A));
      c.drawPath(ring(b1 * r, b2 * r, a1, a2), p);
    }
    if (numbers) {
      final a = (i * 18 - 90) * pi / 180;
      final tp = TextPainter(
        text: TextSpan(
            text: '$n', style: TextStyle(fontSize: r * .15, fontWeight: FontWeight.w800, color: Colors.white)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, center + Offset(cos(a), sin(a)) * r * 1.14 - Offset(tp.width / 2, tp.height / 2));
    }
  }
  final bullHot = highlight?.value == 25;
  c.drawCircle(center, DartsGame.rOuterBull * r,
      p..color = bullHot && highlight!.mult == 1 ? const Color(0xFFFFD23F) : const Color(0xFF1D9A4A));
  c.drawCircle(center, DartsGame.rBull * r,
      p..color = bullHot && highlight!.mult == 2 ? const Color(0xFFFFD23F) : const Color(0xFFE23B45));
}

/// Freccetta vista da dietro-sotto, punta in alto; [s] = altezza.
void paintDart(Canvas c, Offset base, double s, Color color, {double angle = 0}) {
  c.save();
  c.translate(base.dx, base.dy);
  c.rotate(angle);
  final ink = Paint()
    ..color = const Color(0xFF1D1418)
    ..style = PaintingStyle.stroke
    ..strokeWidth = s * .035
    ..strokeJoin = StrokeJoin.round;
  final fill = Paint()..color = color;
  c.drawLine(Offset(0, -s), Offset(0, -s * .62), Paint()
    ..color = const Color(0xFFDDDDDD)
    ..strokeWidth = s * .045
    ..strokeCap = StrokeCap.round);
  final barrel = RRect.fromRectAndRadius(Rect.fromLTWH(-s * .1, -s * .62, s * .2, s * .38), Radius.circular(s * .09));
  c.drawRRect(barrel, fill);
  c.drawRRect(barrel, ink);
  for (final side in [-1.0, 1.0]) {
    final wing = Path()
      ..moveTo(side * s * .06, -s * .26)
      ..lineTo(side * s * .32, s * .26)
      ..lineTo(side * s * .05, s * .08)
      ..close();
    c.drawPath(wing, fill);
    c.drawPath(wing, ink);
  }
  c.restore();
}

/// Scena delle freccette: muro giallo ErasBus con i bus in filigrana, fascia
/// rossa e bianca come la livrea, fermata e strada con la linea gialla.
/// Spazio virtuale 300 × 420.
class DartsPainter extends CustomPainter {
  static const vw = 300.0, vh = 420.0;
  static const boardC = Offset(150, 165), boardR = 82.0;
  static const barY = 298.0, barX0 = 56.0, barX1 = 244.0; // cursore ↔
  static const vBarX = 20.0, vBarY0 = 70.0, vBarY1 = 260.0; // cursore ↕
  static const reach = 1.15; // i cursori coprono un po' più del bersaglio

  final double? u, v; // cursori in [-1, 1] (null = nascosto)
  final List<(Offset, int)> stuck; // freccette piantate: punto normalizzato, chi (0 tu, 1 telefono)
  final (Offset, double, int)? flying; // punto, avanzamento 0..1, chi
  final DartTarget? highlight;
  final bool showHand;
  DartsPainter({this.u, this.v, this.stuck = const [], this.flying, this.highlight, this.showHand = true});

  static Offset toScene(Offset p) => boardC + p * boardR;
  static const who = [Color(0xFFFF5F57), Color(0xFF39A7E8)];

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / vw;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(k);
    final p = Paint();
    canvas.drawRect(const Rect.fromLTWH(0, 0, vw, vh), p..color = const Color(0xFFFFC93C));
    // bus in filigrana
    p.color = const Color(0x1FB2400F);
    for (var y = 6.0, row = 0; y < 330; y += 46, row++) {
      for (var x = (row.isEven ? 6.0 : 40.0); x < vw; x += 70) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, 40, 17), const Radius.circular(5)), p);
        canvas.drawCircle(Offset(x + 9, y + 18), 4, p);
        canvas.drawCircle(Offset(x + 31, y + 18), 4, p);
      }
    }
    // livrea
    canvas.drawRect(const Rect.fromLTWH(0, 326, vw, 38), p..color = const Color(0xFFD63A2F));
    canvas.drawRect(const Rect.fromLTWH(0, 334, vw, 6), p..color = Colors.white);
    p.color = const Color(0xFFFFE7A3);
    for (final x in [14.0, 58.0, 208.0, 252.0]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, 346, 34, 11), const Radius.circular(3)), p);
    }
    // strada
    canvas.drawRect(const Rect.fromLTWH(0, 364, vw, 56), p..color = const Color(0xFF3A3640));
    canvas.drawRect(const Rect.fromLTWH(0, 364, vw, 6), p..color = const Color(0xFF9A96A0));
    p.color = const Color(0xFFFFC93C);
    for (var x = 0.0; x < vw; x += 36) {
      canvas.drawRect(Rect.fromLTWH(x, 398, 22, 4), p);
    }
    // fermata ErasBus
    canvas.drawRect(const Rect.fromLTWH(275, 232, 4, 134), p..color = const Color(0xFF5B5560));
    canvas.drawCircle(const Offset(277, 226), 15, p..color = const Color(0xFFFFC93C));
    canvas.drawCircle(const Offset(277, 226), 15, Paint()
      ..color = const Color(0xFFD63A2F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(269, 219, 16, 9), const Radius.circular(2.5)),
        p..color = const Color(0xFFD63A2F));
    canvas.drawCircle(const Offset(273, 229), 2.2, p..color = const Color(0xFF2B2233));
    canvas.drawCircle(const Offset(281, 229), 2.2, p);

    // bersaglio
    canvas.drawCircle(boardC + const Offset(6, 7), boardR * 1.27, p..color = const Color(0x26000000));
    paintDartboard(canvas, boardC, boardR, highlight: highlight);
    for (final (pt, w) in stuck) {
      final s = toScene(pt);
      paintDart(canvas, s + const Offset(4, 18), 22, who[w], angle: -.25);
    }
    if (flying != null) {
      final (pt, t, w) = flying!;
      final from = const Offset(150, 395), to = toScene(pt) + const Offset(4, 18);
      final e = 1 - (1 - t) * (1 - t);
      paintDart(canvas, Offset.lerp(from, to, e)! - Offset(0, sin(t * pi) * 30), 70 - 48 * e, who[w], angle: -.25 * e);
    }

    // cursori
    final track = Paint()..color = const Color(0xFF2B2233);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(barX0 - 6, barY - 6, barX1 + 6, barY + 6), const Radius.circular(6)), track);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(vBarX - 5, vBarY0 - 6, vBarX + 5, vBarY1 + 6), const Radius.circular(5)),
        p..color = const Color(0x80FFFFFF));
    final knob = Paint()..color = Colors.white;
    if (u != null) {
      final x = boardC.dx + u! * boardR * reach;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, barY), width: 5, height: 26), const Radius.circular(2.5)), knob);
      canvas.drawLine(Offset(x, boardC.dy - boardR * 1.2), Offset(x, barY - 14), Paint()
        ..color = const Color(0x66FFFFFF)
        ..strokeWidth = 1.5);
    }
    if (v != null) {
      final y = boardC.dy + v! * boardR * reach;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(vBarX, y), width: 20, height: 5), const Radius.circular(2.5)),
          Paint()..color = const Color(0xFF2B2233));
      if (u != null) {
        canvas.drawCircle(Offset(boardC.dx + u! * boardR * reach, y), 7, Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
      }
    }
    if (showHand && flying == null) paintDart(canvas, const Offset(150, 400), 70, who[0]);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant DartsPainter old) => true;
}
