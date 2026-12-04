import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:reus_tarragona_bus/l10n/app_localizations.dart';
import '../services/game_sound.dart';
import 'darts_painter.dart';
import 'game_common.dart';
import 'score_pop.dart';
import 'logic/darts_logic.dart';
import 'rewarded_offer.dart';

/// Freccette, 301 contro il telefono. Un tocco ferma il cursore orizzontale,
/// un altro quello verticale: la freccetta parte.
class DartsScreen extends StatefulWidget {
  final Difficulty difficulty;
  const DartsScreen({super.key, this.difficulty = Difficulty.easy});

  @override
  State<DartsScreen> createState() => _DartsScreenState();
}

class _DartsScreenState extends State<DartsScreen> with SingleTickerProviderStateMixin {
  late DartsGame _g;
  late final Ticker _ticker;
  double _t = 0, _t0 = 0; // tempo e inizio della fase del cursore
  int _phase = 0; // 0 cursore ↔, 1 cursore ↕, 2 freccetta in volo / turno del telefono
  double _u = 0;
  final List<(Offset, int)> _stuck = [];
  (Offset, double, int)? _flying;
  String? _last; // ultimo colpo (es. "T20", "Fuori", "Sballato!")
  bool _hint = false; // aiuto attivo per il turno in corso
  int _gen = 0;
  DartTarget? _flash; // settore colpito (lampeggia)
  double _hitAt = -9; // istante dell'ultimo impatto
  int? _popId;
  String _popText = '', _popSub = '';
  int _popCount = 0;

  @override
  void initState() {
    super.initState();
    _g = DartsGame(widget.difficulty.index);
    _ticker = createTicker((e) => setState(() => _t = e.inMicroseconds / 1e6))..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _newGame() {
    setState(() {
      _gen++;
      _g = DartsGame(widget.difficulty.index);
      _phase = 0;
      _t0 = _t;
      _stuck.clear();
      _flying = null;
      _last = null;
      _hint = false;
      _flash = null;
      _popId = null;
    });
  }

  double get _speed => const [.5, .7, .9][widget.difficulty.index] * (_hint ? .5 : 1);

  /// Onda triangolare in [-1, 1]: il cursore va avanti e indietro.
  double get _cursor {
    final x = ((_t - _t0) * _speed * 2) % 4;
    return x < 2 ? x - 1 : 3 - x;
  }

  bool get _myTurn => !_g.isOver && _g.turn == 0 && _phase < 2;

  Future<bool> _wait(int ms) async {
    final gen = _gen;
    await Future.delayed(Duration(milliseconds: ms));
    return mounted && gen == _gen;
  }

  void _tap() {
    if (!_myTurn) return;
    if (_phase == 0) {
      setState(() {
        _u = _cursor;
        _phase = 1;
        _t0 = _t;
      });
      GameSound.instance.play(Sfx.tap);
    } else {
      final p = Offset(_u, _cursor) * DartsPainter.reach;
      setState(() => _phase = 2);
      _throw(p).then((ok) {
        if (ok) _afterThrow();
      });
    }
  }

  Future<bool> _throw(Offset p) async {
    final l = AppLocalizations.of(context)!;
    final who = _g.turn;
    for (var i = 1; i <= 14; i++) {
      if (!await _wait(28)) return false;
      setState(() => _flying = (p, i / 14, who));
    }
    final t = _g.throwAt(p);
    final big = !_g.busted && t != null && (t.mult > 1 || t.value == 25);
    final pts = t == null ? 0 : t.value * t.mult;
    HapticFeedback.lightImpact();
    GameSound.instance.play(_g.busted ? Sfx.wrong : (t == null ? Sfx.thud : Sfx.place));
    setState(() {
      _flying = null;
      _stuck.add((p, who));
      _hitAt = _t;
      _flash = t;
      if (big) {
        _popId = ++_popCount;
        _popText = '$pts';
        _popSub = t.value == 25 ? (t.mult == 2 ? l.dartsBullseye : 'BULL 25') : (t.mult == 3 ? l.dartsTripleN(t.value) : l.dartsDoubleN(t.value));
      }
      _last = _g.busted ? l.dartsBust : (t == null ? l.dartsOut : t.label);
    });
    return true;
  }

  Future<void> _afterThrow() async {
    if (_g.isOver) return setState(() {});
    if (!_g.turnDone) {
      if (_g.turn == 0) {
        setState(() {
          _phase = 0;
          _t0 = _t;
        });
      }
      return;
    }
    if (!await _wait(1000)) return;
    _nextTurn();
    if (_g.turn == 1) await _botTurn();
  }

  void _nextTurn() {
    _g.nextTurn();
    setState(() {
      _stuck.clear();
      _hint = false;
      _last = null;
      _flash = null;
      _popId = null;
      _phase = _g.turn == 0 ? 0 : 2;
      _t0 = _t;
    });
  }

  Future<void> _botTurn() async {
    while (!_g.isOver && _g.turn == 1 && !_g.turnDone) {
      if (!await _wait(700)) return;
      if (!await _throw(_g.botShot())) return;
    }
    if (_g.isOver) return setState(() {});
    if (!await _wait(1100)) return;
    _nextTurn();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final res = _g.winner;
    final checkout = DartsGame.checkout(_g.left[0], 3 - _g.thrown.length);
    final advice = _hint && _g.turn == 0 ? _g.advice() : null;

    final Widget status;
    if (_g.isOver) {
      status = ResultBanner(
        key: ValueKey('darts-$_gen'),
        text: res == 0 ? l.gameYouWin : l.gameYouLose,
        kind: res == 0 ? ResultKind.win : ResultKind.lose,
      );
    } else if (advice != null && _phase < 2) {
      final text = advice.map((t) => t.label).join(' · ');
      status = GameChip(checkout != null ? l.dartsAdvice(text) : l.dartsAim(text));
    } else {
      status = Text(
          _g.turn == 1 ? l.gameThinking : (_phase == 0 ? l.dartsTapH : l.dartsTapV),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant));
    }

    return GameScaffold(
      title: l.gameDarts,
      guardBack: true,
      celebrate: _g.isOver && res == 0,
      children: [
        GameScoreboard(you: _g.left[0], phone: _g.left[1], youTurn: _g.turn == 0 && !_g.isOver, phoneTurn: _g.turn == 1 && !_g.isOver),
        const SizedBox(height: 8),
        Wrap(alignment: WrapAlignment.spaceBetween, runSpacing: 6, children: [
          GameChip(l.dartsDart(_g.thrown.length.clamp(0, 2) + 1)),
          if (_last != null) GameChip(_last!),
        ]),
        StatusSlot(child: status),
        AspectRatio(
          aspectRatio: DartsPainter.vw / DartsPainter.vh,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(fit: StackFit.expand, children: [
              GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => _tap(),
              child: CustomPaint(
                painter: DartsPainter(
                  u: _phase == 0 ? _cursor : (_phase == 1 ? _u : null),
                  v: _phase == 1 ? _cursor : null,
                  stuck: _stuck,
                  flying: _flying,
                  highlight: advice?.first,
                  flash: (_t - _hitAt) < .6 && ((_t - _hitAt) * 8).floor().isEven ? _flash : null,
                  shake: (1 - (_t - _hitAt) / .5).clamp(0.0, 1.0),
                  showHand: _g.turn == 0 && !_g.isOver,
                ),
                child: const SizedBox.expand(),
              ),
            ),
              Align(
                alignment: const Alignment(0, -.35),
                child: BigScorePop(id: _popId, text: _popText, sub: _popSub, color: const Color(0xFFFFD23F)),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        if (_myTurn && !_hint) HintButton(game: 'darts', onGranted: () => setState(() => _hint = true)),
        GameNewAction(onPressed: _newGame),
      ],
    );
  }
}
