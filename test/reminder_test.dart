import 'package:flutter_test/flutter_test.dart';
import 'package:reus_tarragona_bus/services/reminder_service.dart';

void main() {
  test('id promemoria: stabile per la stessa corsa, diverso per corse diverse', () {
    final d = DateTime(2026, 12, 4, 8, 15);
    final id = ReminderService.idFor(d, 'a', 'b');
    expect(ReminderService.idFor(d, 'a', 'b'), id);
    expect(ReminderService.idFor(d.add(const Duration(minutes: 1)), 'a', 'b'), isNot(id));
    expect(ReminderService.idFor(d, 'b', 'a'), isNot(id));
    expect(id, inInclusiveRange(0, 0x7FFFFFFF));
  });
}
