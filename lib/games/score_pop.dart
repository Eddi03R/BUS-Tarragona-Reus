import 'package:flutter/material.dart';

/// Punteggio gigante che rimbalza al centro dello schermo (centro dell'arco, doppi e tripli
/// delle freccette). Cambiando [id] l'animazione riparte; [id] null = nascosto.
class BigScorePop extends StatefulWidget {
  final int? id;
  final String text, sub;
  final Color color;
  const BigScorePop({super.key, required this.id, this.text = '', this.sub = '', this.color = const Color(0xFFFFD23F)});

  @override
  State<BigScorePop> createState() => _BigScorePopState();
}

class _BigScorePopState extends State<BigScorePop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));

  @override
  void initState() {
    super.initState();
    if (widget.id != null) _c.forward();
  }

  @override
  void didUpdateWidget(BigScorePop old) {
    super.didUpdateWidget(old);
    if (widget.id != old.id) widget.id == null ? _c.reset() : _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _outlined(String s, double size, Color fill) {
    final base = TextStyle(fontSize: size, fontWeight: FontWeight.w900, height: 1);
    return Stack(children: [
      Text(s,
          style: base.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = size * .14
                ..strokeJoin = StrokeJoin.round
                ..color = const Color(0xFF2B2233))),
      Text(s, style: base.copyWith(color: fill)),
    ]);
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            if (widget.id == null || t == 0) return const SizedBox.shrink();
            // rimbalzo: entra grande, assesta, poi sale e sparisce
            final scale = t < .18 ? Curves.easeOut.transform(t / .18) * 1.25 : (t < .3 ? 1.25 - .25 * ((t - .18) / .12) : 1.0);
            final opacity = t > .8 ? 1 - (t - .8) / .2 : 1.0;
            final lift = t > .8 ? -(t - .8) / .2 * 24 : 0.0;
            return Center(
              child: Opacity(
                opacity: opacity.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, lift),
                  child: Transform.rotate(
                    angle: t < .3 ? (.3 - t) * -.3 : 0,
                    child: Transform.scale(
                      scale: scale,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        _outlined(widget.text, 72, widget.color),
                        if (widget.sub.isNotEmpty) _outlined(widget.sub, 24, Colors.white),
                      ]),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
}
