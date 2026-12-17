import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reus_tarragona_bus/games/game_art.dart';
import 'package:reus_tarragona_bus/games/game_intro_screen.dart';
import 'package:reus_tarragona_bus/games/pinball_painter.dart';
import 'package:reus_tarragona_bus/games/pinball_screen.dart';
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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.linux; // niente pubblicità: l'aiuto è gratis
  });

  for (final th in PinTheme.values) {
    testWidgets('pinball ${th.name}: il tavolo sta tutto in schermo (schermo corto)', (t) async {
      await t.binding.setSurfaceSize(const Size(411, 780));
      await t.pumpWidget(_app(PinballScreen(theme: th)));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 100));
      expect(t.getRect(find.byType(Listener).last).bottom, lessThan(780 - 76 - 1));
      debugDefaultTargetPlatformOverride = null;
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('pinball ${th.name}: palette a tocco, nessun errore', (t) async {
      await t.binding.setSurfaceSize(const Size(420, 1400));
      await t.pumpWidget(_app(PinballScreen(theme: th)));
      expect(find.text('Palla 1/3'), findsOneWidget);
      expect(find.text('Tocca a sinistra o a destra per le palette'), findsOneWidget);
      final scene = find.byType(Listener).last;
      final r = t.getRect(scene);
      for (var i = 0; i < 40; i++) {
        final g = await t.startGesture(Offset(i.isEven ? r.left + 40 : r.right - 40, r.bottom - 60));
        await t.pump(const Duration(milliseconds: 120));
        await g.up();
        await t.pump(const Duration(milliseconds: 120));
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.binding.setSurfaceSize(null);
    debugDefaultTargetPlatformOverride = null; // va rimesso a posto prima della fine del test
    });
  }

  testWidgets('pinball: finite le 3 palle, il video regala la quarta (una sola volta)', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1400));
    await t.pumpWidget(_app(const PinballScreen()));
    // nessun tocco: le palle cadono da sole
    for (var i = 0; i < 4000 && find.text('Una pallina in più?').evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 33));
    }
    expect(find.text('Una pallina in più?'), findsOneWidget);
    expect(find.textContaining('Partita finita'), findsOneWidget);
    await t.tap(find.text('Continua'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Palla 4/4'), findsOneWidget);
    expect(find.textContaining('Partita finita'), findsNothing);
    // finita anche la quarta: niente seconda offerta
    for (var i = 0; i < 4000 && find.textContaining('Partita finita').evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 33));
    }
    await t.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Partita finita'), findsOneWidget);
    expect(find.text('Una pallina in più?'), findsNothing);
    expect(find.text('Una pallina in più'), findsNothing); // il pulsante non c'è più
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.binding.setSurfaceSize(null);
    debugDefaultTargetPlatformOverride = null; // va rimesso a posto prima della fine del test
  });

  testWidgets('pagina di avvio: si sceglie il tavolo prima di giocare', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1400));
    await t.pumpWidget(_app(const GameIntroScreen(kind: GameKind.pinball)));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Notte neon'), findsOneWidget);
    expect(find.text('Giorno'), findsOneWidget);
    expect(find.text('DIFFICOLTÀ'), findsNothing);
    await t.tap(find.text('Giorno'));
    await t.pump();
    await t.ensureVisible(find.text('Gioca'));
    await t.pump(const Duration(milliseconds: 300));
    final btn = find.widgetWithText(ElevatedButton, 'Gioca');
    await t.tap(btn);
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(PinballScreen), findsOneWidget);
    expect(tester(t).theme, PinTheme.day);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.binding.setSurfaceSize(null);
    debugDefaultTargetPlatformOverride = null; // va rimesso a posto prima della fine del test
  });
}

PinballScreen tester(WidgetTester t) => t.widget<PinballScreen>(find.byType(PinballScreen));
