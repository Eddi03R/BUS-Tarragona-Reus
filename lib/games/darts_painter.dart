import 'dart:math';
import 'package:flutter/material.dart';
import 'logic/darts_logic.dart';

/// Bersaglio delle freccette con centro [c] e bordo del doppio a raggio [r]
/// (i numeri stanno fuori, fino a circa 1,25 r). [highlight] = settore consigliato.
void paintDartboard(Canvas c, Offset center, double r, {DartTarget? highlight, DartTarget? flash, bool numbers = true}) {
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
      final hot = (highlight != null && highlight.value == n && highlight.mult == m) ||
          (flash != null && flash.value == n && flash.mult == m);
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
  bool bull(int m) => (highlight?.value == 25 && highlight!.mult == m) || (flash?.value == 25 && flash!.mult == m);
  c.drawCircle(center, DartsGame.rOuterBull * r, p..color = bull(1) ? const Color(0xFFFFD23F) : const Color(0xFF1D9A4A));
  c.drawCircle(center, DartsGame.rBull * r, p..color = bull(2) ? const Color(0xFFFFD23F) : const Color(0xFFE23B45));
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
/// Tabellone grande (quasi tutta la larghezza) e due linee di mira che lo attraversano.
/// Spazio virtuale 300 × 480.
class DartsPainter extends CustomPainter {
  static const vw = 300.0, vh = 480.0;
  static const boardC = Offset(150, 215), boardR = 112.0;
  static const reach = 1.15; // le linee di mira coprono un po' più del bersaglio

  final double? u, v; // linee di mira in [-1, 1] (null = nascoste): u verticale che corre ↔, v orizzontale che corre ↕
  final List<(Offset, int)> stuck; // freccette piantate: punto normalizzato, chi (0 tu, 1 telefono)
  final (Offset, double, int)? flying; // punto, avanzamento 0..1, chi
  final DartTarget? highlight; // settore evidenziato (aiuto)
  final DartTarget? flash; // settore colpito che lampeggia
  final double shake; // scossone dell'ultima freccetta piantata (1 → 0)
  final bool showHand;
  DartsPainter({
    this.u,
    this.v,
    this.stuck = const [],
    this.flying,
    this.highlight,
    this.flash,
    this.shake = 0,
    this.showHand = true,
  });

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
    for (var y = 6.0, row = 0; y < 380; y += 46, row++) {
      for (var x = (row.isEven ? 6.0 : 40.0); x < vw; x += 70) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, 40, 17), const Radius.circular(5)), p);
        canvas.drawCircle(Offset(x + 9, y + 18), 4, p);
        canvas.drawCircle(Offset(x + 31, y + 18), 4, p);
      }
    }
    // livrea
    canvas.drawRect(const Rect.fromLTWH(0, 392, vw, 38), p..color = const Color(0xFFD63A2F));
    canvas.drawRect(const Rect.fromLTWH(0, 400, vw, 6), p..color = Colors.white);
    p.color = const Color(0xFFFFE7A3);
    for (final x in [14.0, 58.0, 208.0, 252.0]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, 412, 34, 11), const Radius.circular(3)), p);
    }
    // strada
    canvas.drawRect(const Rect.fromLTWH(0, 430, vw, 50), p..color = const Color(0xFF3A3640));
    canvas.drawRect(const Rect.fromLTWH(0, 430, vw, 6), p..color = const Color(0xFF9A96A0));
    p.color = const Color(0xFFFFC93C);
    for (var x = 0.0; x < vw; x += 36) {
      canvas.drawRect(Rect.fromLTWH(x, 462, 22, 4), p);
    }

    // bersaglio grande
    canvas.drawCircle(boardC + const Offset(5, 6), boardR * 1.2, p..color = const Color(0x2E000000));
    paintDartboard(canvas, boardC, boardR, highlight: highlight, flash: flash);
    for (var i = 0; i < stuck.length; i++) {
      final (pt, w) = stuck[i];
      var s = toScene(pt) + const Offset(4, 18);
      if (i == stuck.length - 1 && shake > 0) {
        s += Offset(sin(shake * 40) * 3 * shake, cos(shake * 33) * 2 * shake);
      }
      paintDart(canvas, s, 30, who[w], angle: -.25);
    }
    if (flying != null) {
      final (pt, t, w) = flying!;
      final from = const Offset(150, 452), to = toScene(pt) + const Offset(4, 18);
      final e = 1 - (1 - t) * (1 - t);
      paintDart(canvas, Offset.lerp(from, to, e)! - Offset(0, sin(t * pi) * 36), 78 - 48 * e, who[w], angle: -.25 * e);
    }

    // linee di mira
    final line = Paint()
      ..color = const Color(0xE6FFFFFF)
      ..strokeWidth = 2.2;
    final shadow = Paint()
      ..color = const Color(0x552B2233)
      ..strokeWidth = 4.4;
    final span = boardR * 1.25;
    if (u != null) {
      final x = boardC.dx + u! * boardR * reach;
      canvas.drawLine(Offset(x, boardC.dy - span), Offset(x, boardC.dy + span), shadow);
      canvas.drawLine(Offset(x, boardC.dy - span), Offset(x, boardC.dy + span), line);
    }
    if (v != null && u != null) {
      final y = boardC.dy + v! * boardR * reach, x = boardC.dx + u! * boardR * reach;
      canvas.drawLine(Offset(boardC.dx - span, y), Offset(boardC.dx + span, y), shadow);
      canvas.drawLine(Offset(boardC.dx - span, y), Offset(boardC.dx + span, y), line);
      canvas.drawCircle(Offset(x, y), 9, Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6);
    }
    if (showHand && flying == null) paintDart(canvas, const Offset(150, 470), 78, who[0]);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant DartsPainter old) => true;
}
