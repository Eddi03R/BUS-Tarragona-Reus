import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reus_tarragona_bus/games/archery_screen.dart';
import 'package:reus_tarragona_bus/games/darts_screen.dart';
import 'package:reus_tarragona_bus/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget home) => MaterialApp(
      locale: const Locale('it'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('arco: si mira, si tira e poi tira il telefono', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1400));
    await t.pumpWidget(_app(const ArcheryScreen()));
    final scene = find.byType(AspectRatio);
    for (var i = 0; i < 3; i++) {
      final g = await t.startGesture(t.getCenter(scene));
      await g.moveBy(const Offset(10, -10));
      await t.pump(const Duration(milliseconds: 400));
      await g.up();
      await t.pump(const Duration(seconds: 1)); // volo della freccia
    }
    expect(find.text('Il telefono pensa…'), findsOneWidget);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    expect(find.text('Tieni premuto per tendere, trascina per mirare, lascia per tirare'), findsOneWidget);
    expect(find.text('Volée 2 di 5'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('freccette: due tocchi lanciano una freccetta', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1400));
    await t.pumpWidget(_app(const DartsScreen()));
    final scene = find.byType(AspectRatio);
    expect(find.text('Tocca per fermare il cursore ↔'), findsOneWidget);
    await t.tapAt(t.getCenter(scene));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Ora ferma quello ↕'), findsOneWidget);
    await t.tapAt(t.getCenter(scene));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Freccetta 2 di 3'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.binding.setSurfaceSize(null);
  });
}
