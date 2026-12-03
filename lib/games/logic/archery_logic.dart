import 'dart:math';
import 'dart:ui' show Offset;

/// Tiro con l'arco contro il telefono: 5 volée da 3 frecce ciascuno.
/// Coordinate del bersaglio normalizzate: (0,0) è il centro, 1 è il bordo del bersaglio.
class ArcheryGame {
  static const volleys = 5, arrowsPerVolley = 3;

  final int level; // 0 facile, 1 medio, 2 difficile
  final Random _rand;
  ArcheryGame(this.level, [Random? rand]) : _rand = rand ?? Random() {
    _newWind();
  }

  /// Frecce di ogni volée: [0] tu, [1] telefono.
  final List<List<int>> _scores = [[], []];
  List<int> scores(int who) => _scores[who];
  int total(int who) => _scores[who].fold(0, (a, b) => a + b);

  /// Vento della volée in corso, in "metri al secondo" (negativo = verso sinistra).
  double wind = 0;

  int get volley => min(volleys, _scores[1].length ~/ arrowsPerVolley + 1);

  /// Chi tira adesso: in ogni volée prima tu, poi il telefono.
  int get turn => (_scores[0].length + _scores[1].length) ~/ arrowsPerVolley % 2;
  int get arrowInVolley => _scores[turn].length % arrowsPerVolley + 1;
  bool get isOver => _scores[1].length >= volleys * arrowsPerVolley;

  /// null = pareggio.
  int? get winner => !isOver || total(0) == total(1) ? null : (total(0) > total(1) ? 0 : 1);

  double get maxWind => const [1.5, 2.5, 3.5][level];
  void _newWind() => wind = ((_rand.nextDouble() * 2 - 1) * maxWind * 10).roundToDouble() / 10;

  /// Quanto il vento sposta la freccia sul bersaglio (orizzontale).
  Offset get drift => Offset(wind * .12, 0);

  /// Ampiezza dell'oscillazione del mirino (il fiato).
  double get sway => const [.10, .17, .25][level];
  static Offset swayAt(double t, double amp) => Offset(sin(t * 1.3) * amp, sin(t * 1.9 + 1) * amp * .8);

  /// Punti di un colpo: 10 al centro, 1 sull'anello esterno, 0 fuori.
  static int scoreAt(Offset p) {
    final r = p.distance;
    return r >= 1 ? 0 : 10 - (r * 10).floor();
  }

  /// Registra una freccia di chi tira adesso; dopo l'ultima del telefono cambia il vento.
  int shoot(Offset hit) {
    final s = scoreAt(hit);
    final who = turn;
    _scores[who].add(s);
    if (who == 1 && _scores[1].length % arrowsPerVolley == 0 && !isOver) _newWind();
    return s;
  }

  /// Dove arriva la freccia del telefono: mira al centro compensando il vento, con un errore.
  Offset botShot() {
    double g() => (_rand.nextDouble() + _rand.nextDouble() + _rand.nextDouble() - 1.5) / 1.5;
    final err = const [.42, .28, .17][level];
    final windError = const [.5, .25, .1][level]; // quanto sbaglia a valutare il vento
    return Offset(g() * err - drift.dx * windError, g() * err);
  }
}
