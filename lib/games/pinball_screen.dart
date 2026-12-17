import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:reus_tarragona_bus/l10n/app_localizations.dart';
import '../services/ads_controller.dart';
import '../services/game_sound.dart';
import 'game_common.dart';
import 'logic/pinball_logic.dart';
import 'pinball_painter.dart';
import 'rewarded_offer.dart';
import 'score_pop.dart';

/// Pinball: tocca a sinistra o a destra per le palette. Tre palle a partita; finite
/// quelle, un video regala una palla in più (una volta per partita).
class PinballScreen extends StatefulWidget {
  final PinTheme theme;
  const PinballScreen({super.key, this.theme = PinTheme.neon});

  @override
  State<PinballScreen> createState() => _PinballScreenState();
}

class _PinballScreenState extends State<PinballScreen>
    with SingleTickerProviderStateMixin {
  static const _key = 'pinball';
  late PinballGame _g;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _now = 0, _shake = 0;
  bool _hint = false; // aiuto con video attivo per la palla in corso
  bool _extraUsed = false;
  bool _finished = false; // partita finita (il risultato è già sul banner)
  bool _newRecord = false;
  int? _popId;
  int _popCount = 0;
  String _popText = '', _popSub = '';
  final Map<int, bool> _pointers = {}; // dito → paletta sinistra?

  @override
  void initState() {
    super.initState();
    _g = PinballGame();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _tick(Duration e) {
    final dt = _last == Duration.zero ? 0.0 : (e - _last).inMicroseconds / 1e6;
    _last = e;
    _now = e.inMicroseconds / 1e6;
    _shake *= pow(.86, dt * 60).toDouble();
    if (_shake < .1) _shake = 0;
    _g.step(dt);
    _events();
    setState(() {});
  }

  void _pop(String text, String sub) {
    _popId = ++_popCount;
    _popText = text;
    _popSub = sub;
  }

  void _events() {
    final ev = _g.takeEvents();
    if (ev.isEmpty) return;
    final l = AppLocalizations.of(context)!;
    final snd = GameSound.instance;
    for (final (e, arg) in ev) {
      switch (e) {
        case PinEvent.launch:
          snd.play(Sfx.pinLaunch);
          HapticFeedback.lightImpact();
        case PinEvent.flipper:
          snd.play(Sfx.pinFlipper);
        case PinEvent.bumper:
          snd.play(Sfx.pinBumper);
          HapticFeedback.selectionClick();
          _shake = max(_shake, 3);
        case PinEvent.sling:
          snd.play(Sfx.pinBumper);
          _shake = max(_shake, 1.5);
        case PinEvent.stop:
          snd.play(Sfx.ding);
        case PinEvent.stopsDone:
          snd.play(Sfx.clear);
          HapticFeedback.mediumImpact();
          _shake = max(_shake, 5);
          _pop('x$arg', l.pinballStopsBonus);
        case PinEvent.letter:
          snd.play(Sfx.letterOk);
        case PinEvent.busBonus:
          snd.play(Sfx.tubeDone);
          HapticFeedback.heavyImpact();
          _shake = max(_shake, 6);
          _pop(
            '+${NumberFormat.decimalPattern(Localizations.localeOf(context).toString()).format(arg)}',
            l.pinballBusBonus,
          );
        case PinEvent.drain:
          snd.play(Sfx.pinDrain);
          HapticFeedback.mediumImpact();
          _hint = false;
        case PinEvent.over:
          _end();
      }
    }
  }

  Future<void> _end() async {
    final score = _g.score;
    final record =
        score > 0 && await GameStats.instance.submitHigh(_key, score);
    if (!mounted) return;
    setState(() {
      _finished = true;
      _newRecord = record;
    });
    _offerExtra();
  }

  /// Una sola palla in più per partita, dopo la pubblicità.
  Future<void> _offerExtra() async {
    if (_extraUsed || !_g.over || !mounted || !RewardedOffer.available) return;
    final l = AppLocalizations.of(context)!;
    final ok = await RewardedOffer.ask(
      context,
      game: 'pinball',
      action: 'extra_ball',
      title: l.rewardedBallTitle,
      message: l.rewardedBallMessage,
    );
    if (!ok || !mounted) return;
    setState(() {
      _extraUsed = true;
      _finished = false;
      _newRecord = false;
      _g.addExtraBall();
    });
  }

  final _tableKey = GlobalKey();
  double? _tableTop;

  void _reset() {
    setState(() {
      _g = PinballGame();
      _hint = _extraUsed = _finished = _newRecord = false;
      _popId = null;
      _shake = 0;
      _pointers.clear();
    });
  }

  void _down(PointerDownEvent e, double width) {
    final left = e.localPosition.dx < width / 2;
    _pointers[e.pointer] = left;
    _g.hold(left, true);
  }

  void _up(PointerEvent e) {
    final left = _pointers.remove(e.pointer);
    if (left != null && !_pointers.values.contains(left)) _g.hold(left, false);
  }

  Widget _table(BuildContext context, AppLocalizations l) {
    final neon = widget.theme == PinTheme.neon;
    return LayoutBuilder(
      builder: (context, cons) {
        // Durante la partita la pagina non scorre: il tavolo deve stare tutto sopra il banner.
        final media = MediaQuery.of(context);
        final natural =
            cons.maxWidth * (neon ? 322 / 300 : PinballGame.h / PinballGame.w);
        final reserve =
            (AdsController.instance.showAds ? 64 : 0) +
            media.padding.bottom +
            76;
        final room = media.size.height - (_tableTop ?? 330) - reserve;
        final w =
                cons.maxWidth *
                (room > 200 && room < natural ? room / natural : 1),
            full = w * PinballGame.h / PinballGame.w;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final box = _tableKey.currentContext?.findRenderObject();
          if (!mounted || box is! RenderBox || !box.attached) return;
          final top = box.localToGlobal(Offset.zero).dy;
          if ((top - (_tableTop ?? 0)).abs() > 1) setState(() => _tableTop = top);
        });
        final painter = PinballPainter(
          _g,
          widget.theme,
          _now,
          hint: _hint,
          shake: _shake,
        );
        final Widget scene = neon
            ? Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF0F0830), Color(0xFF1B0F44)],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: full,
                    child: Transform(
                      alignment: Alignment.bottomCenter,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 1 / (2.3 * w))
                        ..rotateX(-.54),
                      child: CustomPaint(
                        painter: painter,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ],
              )
            : CustomPaint(painter: painter, child: const SizedBox.expand());
        return Center(
          child: SizedBox(
            key: _tableKey,
            width: w,
            height: neon ? w * 322 / 300 : full,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) => _down(e, w),
                onPointerUp: _up,
                onPointerCancel: _up,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    scene,
                    Align(
                      alignment: const Alignment(0, -.2),
                      child: BigScorePop(
                        id: _popId,
                        text: _popText,
                        sub: _popSub,
                        color: neon
                            ? const Color(0xFFFF7AD9)
                            : const Color(0xFFFFD23F),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final best = GameStats.instance.high(_key);
    return GameScaffold(
      title: l.gamePinball,
      guardBack: true,
      celebrate: _finished && _newRecord,
      physics: _g.over
          ? const ClampingScrollPhysics()
          : const NeverScrollableScrollPhysics(),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              l.gameScore(_g.score),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(best == null ? l.gameNoRecord : l.gameBestScore(best)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            GameChip(l.pinballBall(_g.ballNo, _g.ballsTotal)),
            if (_g.mult > 1) GameChip('x${_g.mult}'),
          ],
        ),
        StatusSlot(
          child: _finished
              ? ResultBanner(
                  key: ValueKey('pinball-over-${_g.ballsTotal}-${_g.score}'),
                  text: _newRecord ? '${l.gameOver} 🏆' : l.gameOver,
                  kind: _newRecord ? ResultKind.win : ResultKind.lose,
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l.pinballTap,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (!_extraUsed && RewardedOffer.available)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          l.pinballExtraNote,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: .8,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
        _table(context, l),
        const SizedBox(height: 12),
        if (!_g.over && !_hint)
          HintButton(
            game: 'pinball',
            onGranted: () => setState(() => _hint = true),
          ),
        if (_g.over && !_extraUsed && RewardedOffer.available) ...[
          HelpButton(
            freeIcon: Icons.sports_baseball_rounded,
            label: l.rewardedBallButton,
            onPressed: _offerExtra,
          ),
          const SizedBox(height: 10),
        ],
        GameNewAction(onPressed: _reset),
      ],
    );
  }
}
