import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:reus_tarragona_bus/l10n/app_localizations.dart';
import '../services/game_sound.dart';
import 'archery_painter.dart';
import 'game_common.dart';
import 'logic/archery_logic.dart';
import 'rewarded_offer.dart';
import 'score_pop.dart';

/// Tiro con l'arco contro il telefono davanti all'anfiteatro di Tarragona.
/// Tieni premuto e trascina per mirare, lascia per tirare.
class ArcheryScreen extends StatefulWidget {
  final Difficulty difficulty;
  const ArcheryScreen({super.key, this.difficulty = Difficulty.easy});

  @override
  State<ArcheryScreen> createState() => _ArcheryScreenState();
}

class _ArcheryScreenState extends State<ArcheryScreen> with SingleTickerProviderStateMixin {
  late ArcheryGame _g;
  late final Ticker _ticker;
  double _t = 0; // tempo per l'oscillazione del mirino
  Offset? _aim; // mirino (normalizzato), null = non si sta mirando
  double? _holdAt; // istante in cui hai iniziato a tendere l'arco
  double _vibAt = -9; // istante dell'ultimo rilascio (vibrazione della corda)
  int? _popId;
  int _popCount = 0;
  final List<(Offset, int)> _stuck = [];
  final List<int> _stuckScores = [];
  (Offset, double, int)? _flying;
  int _hintVolley = 0; // volée in cui l'aiuto è attivo
  int _gen = 0; // cambia a ogni nuova partita: ferma le attese della precedente
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _g = ArcheryGame(widget.difficulty.index);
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
      _g = ArcheryGame(widget.difficulty.index);
      _aim = null;
      _stuck.clear();
      _stuckScores.clear();
      _flying = null;
      _holdAt = null;
      _popId = null;
      _hintVolley = 0;
      _busy = false;
    });
  }

  bool get _myTurn => !_g.isOver && !_busy && _g.turn == 0;
  Offset get _sway => ArcheryGame.swayAt(_t, _g.sway);

  Future<bool> _wait(int ms) async {
    final gen = _gen;
    await Future.delayed(Duration(milliseconds: ms));
    return mounted && gen == _gen;
  }

  /// Fa volare una freccia fino a [hit] e la registra.
  Future<bool> _fly(Offset hit) async {
    final gen = _gen, who = _g.turn;
    GameSound.instance.play(Sfx.tap);
    for (var i = 1; i <= 12; i++) {
      if (!await _wait(30)) return false;
      setState(() => _flying = (hit, i / 12, who));
    }
    if (gen != _gen) return false;
    final s = _g.shoot(hit);
    HapticFeedback.lightImpact();
    GameSound.instance.play(s >= 9 ? Sfx.correct : (s == 0 ? Sfx.wrong : Sfx.place));
    setState(() {
      _flying = null;
      _stuck.add((hit, who));
      _stuckScores.add(s);
      if (s == 10) _popId = ++_popCount;
    });
    return true;
  }

  /// Quanto è teso l'arco: sale in 1,2 secondi.
  double get _tension => _holdAt == null ? 0 : Curves.easeOut.transform(((_t - _holdAt!) / 1.2).clamp(0.0, 1.0));

  void _down() {
    if (!_myTurn) return;
    // prima freccia di una nuova volée: si tolgono quelle della precedente
    if (_g.arrowInVolley == 1 && _stuck.isNotEmpty) {
      _stuck.clear();
      _stuckScores.clear();
    }
    setState(() {
      _aim = Offset.zero;
      _holdAt = _t;
      _popId = null;
    });
  }

  void _move(Offset delta, double scale) {
    if (_aim == null) return;
    final a = _aim! + delta / (ArcheryPainter.targetR * scale) * .55;
    setState(() => _aim = Offset(a.dx.clamp(-1.8, 1.8), a.dy.clamp(-1.8, 1.8)));
  }

  void _cancel() => setState(() {
        _aim = null;
        _holdAt = null;
      });

  Future<void> _release() async {
    final aim = _aim, power = _tension, held = _holdAt == null ? 0.0 : _t - _holdAt!;
    if (aim == null || !_myTurn) return;
    if (held < .15) return _cancel(); // un tocco veloce non tira
    final droop = (1 - power) * (1 - power) * 1.1; // poca tensione: la freccia cade in basso
    setState(() {
      _aim = null;
      _holdAt = null;
      _vibAt = _t;
      _busy = true;
    });
    if (!await _fly(aim + _sway + _g.drift + Offset(0, droop))) return;
    if (_g.turn == 1) {
      await _botVolley();
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _botVolley() async {
    if (!await _wait(900)) return;
    setState(() => _popId = null);
    while (!_g.isOver && _g.turn == 1) {
      if (!await _wait(650)) return;
      if (!await _fly(_g.botShot())) return;
    }
    if (!await _wait(600)) return;
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final res = _g.winner;
    final wind = _g.wind.abs().toStringAsFixed(1).replaceAll('.', ',');
    final arrow = _g.wind == 0 ? '' : (_g.wind < 0 ? '← ' : '→ ');
    final hintOn = _hintVolley == _g.volley && _g.turn == 0 && !_g.isOver;

    final Widget status;
    if (_g.isOver) {
      status = ResultBanner(
        key: ValueKey('archery-$_gen'),
        text: res == null ? l.gameDraw : (res == 0 ? l.gameYouWin : l.gameYouLose),
        kind: res == null ? ResultKind.neutral : (res == 0 ? ResultKind.win : ResultKind.lose),
      );
    } else {
      status = Text(_g.turn == 1 ? l.gameThinking : l.archeryHint,
          textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant));
    }

    Widget chip(int who, int score) => Container(
          width: 26,
          height: 26,
          margin: const EdgeInsets.only(right: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: ArcheryPainter.who[who], shape: BoxShape.circle),
          child: Text('$score', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
        );

    return GameScaffold(
      title: l.gameArchery,
      guardBack: true,
      celebrate: _g.isOver && res == 0,
      // mentre si mira la pagina non deve scorrere
      physics: _aim != null ? const NeverScrollableScrollPhysics() : null,
      children: [
        GameScoreboard(you: _g.total(0), phone: _g.total(1), youTurn: _myTurn, phoneTurn: !_g.isOver && _g.turn == 1),
        const SizedBox(height: 8),
        Wrap(alignment: WrapAlignment.spaceBetween, runSpacing: 6, children: [
          GameChip(l.archeryVolley(_g.volley, ArcheryGame.volleys)),
          GameChip('$arrow${l.archeryWind(wind)}'),
        ]),
        const SizedBox(height: 8),
        // frecce della volée in corso (tue rosse, del telefono blu)
        SizedBox(
          height: 26,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < _stuck.length; i++) chip(_stuck[i].$2, _stuckScores[i]),
          ]),
        ),
        StatusSlot(child: status),
        AspectRatio(
          aspectRatio: ArcheryPainter.vw / ArcheryPainter.vh,
          child: LayoutBuilder(builder: (context, box) {
            final scale = box.maxWidth / ArcheryPainter.vw;
            return ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) => _down(),
                onPointerMove: (e) => _move(e.delta, scale),
                onPointerUp: (_) => _release(),
                onPointerCancel: (_) => _cancel(),
                child: Stack(fit: StackFit.expand, children: [
                  CustomPaint(
                    painter: ArcheryPainter(
                      tension: _tension,
                      vib: (1 - (_t - _vibAt) / .8).clamp(0.0, 1.0),
                      showArrow: _flying == null,
                      aim: _aim == null ? null : _aim! + _sway,
                      hint: hintOn ? Offset.zero - _g.drift : null,
                      stuck: _stuck,
                      flying: _flying,
                    ),
                  ),
                  Align(
                    alignment: const Alignment(0, .1),
                    child: BigScorePop(id: _popId, text: '10!', sub: l.archeryCenter),
                  ),
                ]),
              ),
            );
          }),
        ),
        const SizedBox(height: 12),
        if (_myTurn && !hintOn)
          HintButton(game: 'archery', onGranted: () => setState(() => _hintVolley = _g.volley)),
        GameNewAction(onPressed: _newGame),
      ],
    );
  }
}
