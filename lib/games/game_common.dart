import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:reus_tarragona_bus/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/game_sound.dart';
import '../services/leaderboard.dart';
import 'game_art.dart';
import 'rewarded_offer.dart';

enum Difficulty { easy, medium, hard }

String difficultyLabel(AppLocalizations l, Difficulty d) {
  switch (d) {
    case Difficulty.easy:
      return l.difficultyEasy;
    case Difficulty.medium:
      return l.difficultyMedium;
    case Difficulty.hard:
      return l.difficultyHard;
  }
}

/// Millisecondi → "m:ss".
String fmtTime(int ms) {
  final s = ms ~/ 1000;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Record e progressi dei giochi, salvati sul dispositivo.
class GameStats extends ChangeNotifier {
  GameStats._();
  static final GameStats instance = GameStats._();

  static const _bestPrefix = 'game_best_';
  static const _valuePrefix = 'game_val_';
  final Map<String, int> _best = {};
  final Map<String, int> _values = {};

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        if (k.startsWith(_bestPrefix)) {
          _best[k.substring(_bestPrefix.length)] = prefs.getInt(k) ?? 0;
        } else if (k.startsWith(_valuePrefix)) {
          _values[k.substring(_valuePrefix.length)] = prefs.getInt(k) ?? 0;
        }
      }
    } catch (_) {}
    notifyListeners();
  }

  /// Record (più basso = meglio, es. tempo o mosse).
  int? best(String key) => _best[key];

  /// Salva se è un nuovo record; restituisce true in quel caso.
  Future<bool> submitBest(String key, int value) async {
    final old = _best[key];
    if (old != null && old <= value) return false;
    _best[key] = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('$_bestPrefix$key', value);
    } catch (_) {}
    return true;
  }

  /// Punteggio massimo (più alto = meglio, es. punti). True se è un nuovo record.
  Future<bool> submitHigh(String key, int value) async {
    final old = _values['high_$key'];
    if (old != null && old >= value) return false;
    await setValue('high_$key', value);
    return true;
  }

  int? high(String key) => _values['high_$key'];

  /// Quanti record sono stati raggiunti (tempi migliori + punteggi massimi).
  int get recordCount => _best.length + _values.keys.where((k) => k.startsWith('high_')).length;

  /// Giochi preferiti (stella nell'elenco giochi): vanno in cima.
  bool isFavorite(String game) => (_values['fav_$game'] ?? 0) == 1;
  Future<void> toggleFavorite(String game) => setValue('fav_$game', isFavorite(game) ? 0 : 1);

  /// Quante volte hai aperto il gioco (serve al nastro "Più giocati").
  int plays(String game) => _values['plays_$game'] ?? 0;
  Future<void> addPlay(String game) => setValue('plays_$game', plays(game) + 1);

  int value(String key, [int fallback = 0]) => _values[key] ?? fallback;

  Future<void> setValue(String key, int value) async {
    _values[key] = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('$_valuePrefix$key', value);
    } catch (_) {}
  }
}

/// Selettore di difficoltà (Facile / Medio / Difficile).
class DifficultyChips extends StatelessWidget {
  final Difficulty value;
  final ValueChanged<Difficulty> onChanged;
  const DifficultyChips({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Wrap(
      spacing: 8,
      children: [
        for (final d in Difficulty.values)
          ChoiceChip(
            label: Text(difficultyLabel(l, d)),
            selected: value == d,
            onSelected: (_) => onChanged(d),
          ),
      ],
    );
  }
}

/// Bottoni dei giochi: stesse dimensioni degli altri pulsanti dell'app
/// (larghezza piena, altezza 16+16, angoli 16, testo 16 semibold).
class GameButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  const GameButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.primary = true,
  });

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
    const padding = EdgeInsets.symmetric(vertical: 16, horizontal: 12);
    const text = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);
    // Icona + testo in un Row centrato: con etichette lunghe (a capo su più
    // righe) l'icona resta vicina al testo invece di staccarsi sul bordo.
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 10),
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
    return SizedBox(
      width: double.infinity,
      child: primary
          ? ElevatedButton(
              style: ElevatedButton.styleFrom(padding: padding),
              onPressed: onPressed,
              child: content,
            )
          : OutlinedButton(
              style: OutlinedButton.styleFrom(padding: padding, shape: shape, textStyle: text),
              onPressed: onPressed,
              child: content,
            ),
    );
  }
}

/// Azioni del gioco mostrate nella barra del titolo: "Nuova partita" e "Suggerimento".
/// Le schermate non disegnano più i due pulsanti: mettono tra i figli [GameNewAction] e
/// [HintButton], che si registrano qui. A fine partita ([ResultBanner]) compare anche il
/// pulsante "Rigioca" in fondo, se la schermata ha registrato "Nuova partita".
class GameActions extends ChangeNotifier {
  VoidCallback? onNew;
  Future<void> Function()? onHint;
  bool hintSeen = false; // una volta comparso, il suggerimento resta nella barra (spento)
  int _over = 0;
  bool _disposed = false;
  bool get over => _over > 0;

  void _later(void Function() change) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed) return;
      change();
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _GameActionsScope extends InheritedWidget {
  final GameActions actions;
  const _GameActionsScope({required this.actions, required super.child});

  @override
  bool updateShouldNotify(_GameActionsScope old) => false;
}

GameActions? _actionsOf(BuildContext context) =>
    context.getInheritedWidgetOfExactType<_GameActionsScope>()?.actions;

/// Si registra come "Nuova partita" della barra del titolo; non disegna nulla.
class GameNewAction extends StatefulWidget {
  final VoidCallback onPressed;
  const GameNewAction({super.key, required this.onPressed});

  @override
  State<GameNewAction> createState() => _GameNewActionState();
}

class _GameNewActionState extends State<GameNewAction> {
  GameActions? _a;
  late VoidCallback _cb;

  @override
  void initState() {
    super.initState();
    _cb = () => widget.onPressed();
    _a = _actionsOf(context);
    _a?._later(() => _a!.onNew = _cb);
  }

  @override
  void didUpdateWidget(GameNewAction old) {
    super.didUpdateWidget(old);
    // _cb chiama sempre l'onPressed più recente: niente da riregistrare
  }

  @override
  void dispose() {
    final a = _a, cb = _cb;
    a?._later(() {
      if (a.onNew == cb) a.onNew = null;
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Si registra come "Suggerimento" della barra del titolo; non disegna nulla.
class GameHintAction extends StatefulWidget {
  final Future<void> Function() onPressed;
  const GameHintAction({super.key, required this.onPressed});

  @override
  State<GameHintAction> createState() => _GameHintActionState();
}

class _GameHintActionState extends State<GameHintAction> {
  GameActions? _a;
  late Future<void> Function() _cb;

  @override
  void initState() {
    super.initState();
    _cb = () => widget.onPressed();
    _a = _actionsOf(context);
    _a?._later(() {
      _a!.onHint = _cb;
      _a!.hintSeen = true;
    });
  }

  @override
  void dispose() {
    final a = _a, cb = _cb;
    a?._later(() {
      if (a.onHint == cb) a.onHint = null;
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Riquadri "Tu / Telefono" con il punteggio: il giocatore di turno ha il bordo evidenziato.
class GameScoreboard extends StatelessWidget {
  final int you, phone;
  final bool youTurn, phoneTurn;
  final String? youSub, phoneSub; // es. simbolo (X, O) o colore
  const GameScoreboard({
    super.key,
    required this.you,
    required this.phone,
    required this.youTurn,
    required this.phoneTurn,
    this.youSub,
    this.phoneSub,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    Widget tile(String name, String? sub, int score, bool on, IconData icon, Color avatar) {
      final scheme = Theme.of(context).colorScheme;
      return Expanded(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: on ? scheme.surface : scheme.primaryContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: on ? scheme.primary : Colors.transparent, width: 2),
          ),
          child: Row(children: [
            CircleAvatar(radius: 13, backgroundColor: avatar, child: Icon(icon, size: 15, color: Colors.white)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
                if (sub != null) Text(sub, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              ]),
            ),
            Text('$score',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        ),
      );
    }

    final scheme = Theme.of(context).colorScheme;
    return Row(children: [
      tile(l.gameYou, youSub, you, youTurn, Icons.person_rounded, scheme.primary),
      const SizedBox(width: 8),
      tile(l.gamePhone, phoneSub, phone, phoneTurn, Icons.smartphone_rounded, scheme.outline),
    ]);
  }
}

/// Come [GameScoreboard], ma col conto delle partite vinte e perse a questo gioco (profilo).
class GameRecordScoreboard extends StatelessWidget {
  final GameKind kind;
  final bool youTurn, phoneTurn;
  final String? youSub, phoneSub;
  const GameRecordScoreboard(
      {super.key, required this.kind, required this.youTurn, required this.phoneTurn, this.youSub, this.phoneSub});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: GameStats.instance,
        builder: (_, __) => GameScoreboard(
          you: Leaderboard.instance.wins(kind),
          phone: Leaderboard.instance.losses(kind),
          youTurn: youTurn,
          phoneTurn: phoneTurn,
          youSub: youSub,
          phoneSub: phoneSub,
        ),
      );
}

/// Etichetta piccola (per esempio la difficoltà) al posto del messaggio di stato quando non c'è niente da dire.
class GameChip extends StatelessWidget {
  final String text;
  const GameChip(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(999)),
      child: Text(text,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: scheme.onSecondaryContainer)),
    );
  }
}

enum ResultKind { win, lose, neutral }

/// Risultato di una partita: compare con una piccola animazione
/// (vittoria: rimbalzo, sconfitta: scossa). Usa una [key] diversa per ripeterla.
///
/// Compare in tutti i giochi, quindi qui parte anche il suono dell'esito:
/// fanfara se vinci, "trombone triste" se perdi (con i suoni accesi).
class ResultBanner extends StatefulWidget {
  final String text;
  final ResultKind kind;
  const ResultBanner({super.key, required this.text, required this.kind});

  @override
  State<ResultBanner> createState() => _ResultBannerState();
}

class _ResultBannerState extends State<ResultBanner> {
  GameActions? _actions;

  @override
  void dispose() {
    final a = _actions;
    a?._later(() => a._over--);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _actions = _actionsOf(context);
    _actions?._later(() => _actions!._over++);
    // vinte/perse per il profilo e le classifiche (il gioco lo dice GameSession)
    final session = context.getInheritedWidgetOfExactType<GameSession>();
    if (session != null) {
      Leaderboard.instance.record(session.kind, session.difficulty, widget.kind, once: session.once);
    }
    // Un attimo di ritardo: lascia finire il suono dell'ultima mossa
    // (esplosione, cattura…) prima del verdetto.
    GameSound.instance.play(
      switch (widget.kind) {
        ResultKind.win => Sfx.win,
        ResultKind.lose => Sfx.lose,
        ResultKind.neutral => Sfx.draw,
      },
      delay: const Duration(milliseconds: 350),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    final kind = widget.kind;
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg, icon) = switch (kind) {
      ResultKind.win => (Colors.green.shade600, Colors.white, Icons.emoji_events_rounded),
      ResultKind.lose => (Colors.red.shade600, Colors.white, Icons.sentiment_dissatisfied_rounded),
      ResultKind.neutral => (scheme.secondaryContainer, scheme.onSecondaryContainer, Icons.handshake_rounded),
    };
    final win = kind == ResultKind.win;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: win ? 900 : 650),
      curve: win ? Curves.elasticOut : Curves.easeOut,
      builder: (context, t, child) {
        final shake = kind == ResultKind.lose ? sin(t * pi * 8) * (1 - t) * 14 : 0.0;
        return Transform.translate(
          offset: Offset(shake, 0),
          child: Transform.scale(
            scale: win ? 0.4 + 0.6 * t : 0.85 + 0.15 * t,
            child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
          ),
        );
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: fg),
            const SizedBox(width: 10),
            Flexible(
              child: Text(text,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: fg)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dice ai widget sotto (ResultBanner) a quale gioco e difficoltà appartiene la
/// partita in corso. `once`: chiave per contare il risultato una volta sola.
class GameSession extends InheritedWidget {
  final GameKind kind;
  final Difficulty difficulty;
  final String? once;
  const GameSession({super.key, required this.kind, required this.difficulty, this.once, required super.child});

  @override
  bool updateShouldNotify(GameSession old) => false;
}

/// Spazio di altezza fissa per messaggi e risultati: così, quando compare il
/// riquadro di vittoria o sconfitta, l'area di gioco sotto non si sposta.
class StatusSlot extends StatelessWidget {
  final Widget child;
  const StatusSlot({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 68, child: Center(child: child));
}

/// Coriandoli che cadono per ~3 secondi (compaiono quando si vince).
class ConfettiOverlay extends StatefulWidget {
  const ConfettiOverlay({super.key});

  @override
  State<ConfettiOverlay> createState() => _ConfettiOverlayState();
}

class _Piece {
  final double x, delay, speed, size, sway, spin;
  final Color color;
  const _Piece(this.x, this.delay, this.speed, this.size, this.sway, this.spin, this.color);
}

class _ConfettiOverlayState extends State<ConfettiOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..forward();
  late final List<_Piece> _pieces;

  @override
  void initState() {
    super.initState();
    HapticFeedback.mediumImpact();
    final r = Random();
    const colors = [
      Colors.red, Colors.amber, Colors.green, Colors.blue, Colors.purple, Colors.orange, Colors.pink,
    ];
    _pieces = List.generate(
      70,
      (_) => _Piece(
        r.nextDouble(),
        r.nextDouble() * 0.35,
        0.8 + r.nextDouble() * 0.5,
        6 + r.nextDouble() * 7,
        1 + r.nextDouble() * 3,
        (r.nextDouble() - 0.5) * 12,
        colors[r.nextInt(colors.length)],
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => CustomPaint(painter: _ConfettiPainter(_pieces, _c.value)),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final List<_Piece> pieces;
  final double t;
  _ConfettiPainter(this.pieces, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in pieces) {
      final progress = ((t - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
      if (progress <= 0 || progress >= 1) continue;
      final y = -20 + progress * p.speed * (size.height + 40);
      final x = p.x * size.width + sin(progress * pi * p.sway) * 24;
      final opacity = progress > 0.85 ? (1 - progress) / 0.15 : 1.0;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(progress * p.spin);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.55),
          const Radius.circular(2),
        ),
        Paint()..color = p.color.withOpacity(opacity),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => old.t != t;
}

/// Struttura comune delle schermate di gioco.
/// Senza l'effetto "elastico" di fine scorrimento, con [physics] per bloccare
/// lo scroll mentre si trascina sul campo e [celebrate] per i coriandoli.
class GameScaffold extends StatefulWidget {
  final String title;
  final List<Widget> children;
  final ScrollPhysics? physics;
  final bool celebrate;

  /// Nei giochi a scorrimento il gesto "indietro" di Android (swipe dal bordo)
  /// parte per sbaglio: con [guardBack] serve farlo due volte per uscire.
  final bool guardBack;

  /// Pulsanti fissi in fondo alla pagina (non scorrono con il gioco).
  final Widget? bottom;
  const GameScaffold({
    super.key,
    required this.title,
    required this.children,
    this.physics,
    this.celebrate = false,
    this.guardBack = false,
    this.bottom,
  });

  @override
  State<GameScaffold> createState() => _GameScaffoldState();
}

class _GameScaffoldState extends State<GameScaffold> {
  DateTime? _lastBack;
  final _actions = GameActions();

  @override
  void dispose() {
    _actions.dispose();
    super.dispose();
  }

  /// Icone "Suggerimento" e "Nuova partita" nella barra del titolo.
  List<Widget> _barActions(AppLocalizations l) => [
        if (_actions.hintSeen)
          IconButton(
            tooltip: l.rewardedHintButton,
            icon: Icon(RewardedOffer.icon(Icons.lightbulb_outline_rounded)),
            onPressed: _actions.onHint == null ? null : () => _actions.onHint!(),
          ),
        if (_actions.onNew != null)
          IconButton(
            tooltip: l.gameNew,
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _actions.onNew,
          ),
      ];

  void _onBack() {
    final now = DateTime.now();
    if (_lastBack != null && now.difference(_lastBack!) < const Duration(seconds: 2)) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      Navigator.of(context).pop();
      return;
    }
    _lastBack = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context)!.gameBackAgain),
        duration: const Duration(seconds: 2),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return _GameActionsScope(
      actions: _actions,
      child: PopScope(
      canPop: !widget.guardBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          actions: [ListenableBuilder(listenable: _actions, builder: (_, __) => Row(children: _barActions(l)))],
          // La freccia in alto esce subito: la protezione vale solo per il gesto.
          leading: widget.guardBack ? BackButton(onPressed: () => Navigator.of(context).pop()) : null,
        ),
        body: SafeArea(
          child: Stack(
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    children: [
                      Expanded(
                        child: ScrollConfiguration(
                          behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
                          child: ListenableBuilder(
                            listenable: _actions,
                            builder: (_, __) => ListView(
                              physics: widget.physics ?? const ClampingScrollPhysics(),
                              // a fine partita il pulsante "Rigioca" galleggia in fondo: spazio per scorrere sotto
                              padding: EdgeInsets.fromLTRB(
                                  20, 20, 20, _actions.over && _actions.onNew != null ? 96 : (widget.bottom == null ? 20 : 8)),
                              children: widget.children,
                            ),
                          ),
                        ),
                      ),
                      if (widget.bottom != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                          child: widget.bottom,
                        ),
                    ],
                  ),
                ),
              ),
              ListenableBuilder(
                listenable: _actions,
                builder: (_, __) => _actions.over && _actions.onNew != null
                    ? Positioned(
                        left: 20,
                        right: 20,
                        bottom: 16,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: Material(
                              elevation: 6,
                              borderRadius: BorderRadius.circular(16),
                              child: GameButton(onPressed: _actions.onNew, icon: Icons.refresh_rounded, label: l.gameNew),
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              if (widget.celebrate) const Positioned.fill(child: IgnorePointer(child: ConfettiOverlay())),
            ],
          ),
        ),
      ),
    ),
    );
  }
}
