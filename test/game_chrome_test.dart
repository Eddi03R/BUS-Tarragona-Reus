import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reus_tarragona_bus/games/game_common.dart';
import 'package:reus_tarragona_bus/games/tictactoe_screen.dart';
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

/// Area di gioco: "Nuova partita" e suggerimento stanno nella barra del titolo,
/// "Rigioca" compare in fondo solo a partita finita.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  });

  Future<void> settle(WidgetTester t) async {
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
  }

  testWidgets('Tris: icone nella barra, tabellone con i due giocatori', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 900));
    await t.pumpWidget(_app(const TicTacToeScreen()));
    await settle(t);
    expect(find.byTooltip('Nuova partita'), findsOneWidget);
    expect(find.byTooltip('Chiedi un aiuto'), findsOneWidget);
    expect(find.text('Tu'), findsOneWidget);
    expect(find.text('Telefono'), findsOneWidget);
    expect(find.text('Nuova partita'), findsNothing); // nessun pulsante grande
    await t.pumpWidget(const SizedBox());
    await t.binding.setSurfaceSize(null);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a fine partita compare "Rigioca" e ricomincia', (t) async {
    var newGames = 0;
    await t.binding.setSurfaceSize(const Size(420, 900));
    await t.pumpWidget(_app(GameScaffold(
      title: 'Prova',
      children: [
        const ResultBanner(text: 'Hai vinto!', kind: ResultKind.neutral),
        GameNewAction(onPressed: () => newGames++),
      ],
    )));
    await settle(t);
    expect(find.text('Nuova partita'), findsOneWidget); // il pulsante in fondo
    await t.tap(find.text('Nuova partita'));
    expect(newGames, 1);
    await t.tap(find.byTooltip('Nuova partita'));
    expect(newGames, 2);
    await t.pumpWidget(const SizedBox());
    await t.binding.setSurfaceSize(null);
    debugDefaultTargetPlatformOverride = null;
  });
}
