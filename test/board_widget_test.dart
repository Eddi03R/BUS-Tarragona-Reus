import 'package:flutter_test/flutter_test.dart';
import 'package:reus_tarragona_bus/services/leaderboard.dart';
import 'package:reus_tarragona_bus/services/widget_sync.dart';

void main() {
  test('widget classifica: primi 3 e posizione di chi gioca', () {
    final rows = [
      const WeekRow('a', 'anna', 3, 6, {'chess': 4}),
      const WeekRow('b', 'marta', 2, 0, {'chess': 9, 'hangman': 5}),
      const WeekRow('c', 'tu', 1, 3, {'chess': 2}),
      const WeekRow('d', 'lukas', 1, 5, {'chess': 7}),
      const WeekRow('e', 'zero', 1, 0, {}),
    ];
    final d = WidgetSync.boardData(rows, 'c', 'tu');
    final wins = d['wins'] as Map;
    expect((wins['rows'] as List).map((r) => r['n']), ['marta', 'lukas', 'anna']);
    expect((wins['me'] as Map)['rank'], 4);
    expect(wins['count'], 4); // chi ha 0 vittorie non compare
    final ch = d['ch'] as Map;
    expect((ch['rows'] as List).map((r) => r['n']), ['anna', 'lukas', 'tu']);
    expect(((ch['rows'] as List)[2] as Map)['me'], true);
    expect(d['hasName'], true);
  });
}
