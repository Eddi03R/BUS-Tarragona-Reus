import 'dart:convert';
import 'dart:ui' show Locale, PlatformDispatcher;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:reus_tarragona_bus/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/schedule_repository.dart';
import 'calendar_resolver.dart';
import 'journey_planner.dart';
import '../screens/arcade_screen.dart';
import '../screens/info_screen.dart';
import '../screens/player_profile_screen.dart';
import '../games/game_common.dart' show difficultyLabel;
import '../games/game_intro_screen.dart' show gameTitle;
import 'leaderboard.dart';
import '../theme/app_theme.dart';
import 'locale_controller.dart';
import 'my_places_controller.dart';
import 'theme_controller.dart';

/// Una corsa pronta per il widget: partenza e arrivo.
class WidgetTrip {
  final DateTime departure;
  final DateTime arrival;
  const WidgetTrip(this.departure, this.arrival);
}

/// Prepara per il widget (Android e iOS) le prossime corse di "Casa" e "Fermata
/// abituale" e le salva in SharedPreferences, dove il widget le legge anche
/// quando l'app è chiusa. Copre 72 ore, quindi resta valido per qualche giorno.
class WidgetSync with WidgetsBindingObserver {
  WidgetSync._();
  static final WidgetSync instance = WidgetSync._();

  static const _channel = MethodChannel('app.lumelabs.bustarragona/widget');
  static const _prefKey = 'widget_data';
  static const _boardKey = 'lb_widget_data';
  DateTime _lastBoard = DateTime.fromMillisecondsSinceEpoch(0);
  static const hoursAhead = 72;
  static const maxTrips = 10;

  bool _started = false;

  /// Navigatore dell'app: serve ai pulsanti del widget (Info, Giochi) per aprire
  /// la schermata giusta anche con l'app già aperta.
  static final navigatorKey = GlobalKey<NavigatorState>();

  static const _iosGroup = 'group.app.lumelabs.bustarragona';

  bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  bool get _supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || _ios);

  void start() {
    if (!_supported || _started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    MyPlacesController.instance.addListener(sync);
    LocaleController.instance.addListener(sync);
    ThemeController.instance.addListener(sync); // il widget segue il tema scelto
    Leaderboard.instance.addListener(() => syncBoard());
    if (_ios) {
      HomeWidget.setAppGroupId(_iosGroup);
      sync();
      syncBoard();
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') _open(call.arguments as String?);
    });
    sync();
    syncBoard();
    // Avvio da un pulsante del widget (app chiusa): apre la schermata dopo il primo frame.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        _open(await _channel.invokeMethod<String>('getInitialTarget'));
      } catch (_) {}
    });
  }

  /// Apre la schermata chiesta da un pulsante del widget ("info" o "games").
  void _open(String? target) {
    final nav = navigatorKey.currentState;
    if (nav == null || target == null) return;
    final Widget? page = switch (target) {
      'info' => const InfoScreen(),
      'games' => const ArcadeScreen(),
      'profile' => const PlayerProfileScreen(),
      _ => null,
    };
    if (page != null) nav.push(MaterialPageRoute<void>(builder: (_) => page));
  }

  /// Colori del widget presi dal tema scelto nell'app: una tavolozza per il
  /// chiaro e una per lo scuro. Con tema "Sistema" il widget sceglie da solo
  /// in base alla modalità del telefono; i temi speciali (Halloween, Natale,
  /// festivi) hanno una modalità fissa.
  @visibleForTesting
  static Map<String, dynamic> themeData() {
    final t = ThemeController.instance;
    final ThemeData light, dark;
    final String follow;
    if (t.festive != null) {
      light = dark = t.festive!.build();
      follow = t.festive!.brightness == Brightness.dark ? 'dark' : 'light';
    } else if (t.isHalloween) {
      light = dark = AppTheme.halloween();
      follow = 'dark';
    } else if (t.isChristmas) {
      light = dark = AppTheme.christmas();
      follow = 'light';
    } else {
      light = AppTheme.light(t.seedColor);
      dark = AppTheme.dark(t.seedColor);
      follow = t.themeMode.name; // system | light | dark
    }
    Map<String, int> pal(ThemeData d) {
      final c = d.colorScheme;
      return {
        'bg': c.surface.toARGB32(),
        'text': c.onSurface.toARGB32(),
        'muted': c.onSurfaceVariant.toARGB32(),
        'accent': c.primary.toARGB32(),
        'btnBg': c.primaryContainer.toARGB32(),
        'btnFg': c.onPrimaryContainer.toARGB32(),
      };
    }
    return {'follow': follow, 'light': pal(light), 'dark': pal(dark)};
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed || state == AppLifecycleState.paused) sync();
    if (state == AppLifecycleState.resumed) syncBoard();
  }

  /// Dati del widget classifica: i primi 3 per vittorie della settimana, i primi 3
  /// della sfida e la posizione di chi gioca ([myUid]).
  @visibleForTesting
  static Map<String, dynamic> boardData(List<WeekRow> rows, String? myUid, String? name) {
    Map<String, dynamic> top(int Function(WeekRow) v) {
      final s = [for (final r in rows) if (v(r) > 0) r]..sort((a, b) => v(b).compareTo(v(a)));
      final i = s.indexWhere((r) => r.uid == myUid);
      return {
        'rows': [for (final r in s.take(3)) {'n': r.name, 'v': v(r), 'me': r.uid == myUid}],
        'me': i < 0 ? null : {'rank': i + 1, 'v': v(s[i])},
        'count': s.length,
      };
    }

    return {
      'hasName': name != null,
      'wins': top((r) => r.wins.values.fold(0, (a, b) => a + b)),
      'ch': top((r) => r.ch),
    };
  }

  /// Aggiorna il widget classifica (rete: al massimo una volta al minuto).
  Future<void> syncBoard() async {
    if (!_supported || DateTime.now().difference(_lastBoard) < const Duration(minutes: 1)) return;
    _lastBoard = DateTime.now();
    try {
      final lb = Leaderboard.instance;
      final week = Leaderboard.weekOf(DateTime.now());
      // senza nome niente accesso anonimo né rete (privacy): il widget mostra solo l'invito
      final rows = lb.name == null ? <WeekRow>[] : await lb.fetchWeek(week);
      if (rows == null) return; // offline: restano gli ultimi dati
      final l = await _l10n();
      final (game, diff) = Leaderboard.challengeFor(week);
      final data = {
        ...boardData(rows, lb.myUid, lb.name),
        'labels': {
          'title': l.weeklyTitle,
          'wins': l.profileWon,
          'game': '${gameTitle(l, game)} · ${difficultyLabel(l, diff)}',
          'empty': lb.name == null ? l.challengeNoName : l.weeklyEmpty,
          'noName': l.challengeNoName,
        },
        'theme': themeData(),
      };
      if (_ios) {
        await HomeWidget.saveWidgetData<String>(_boardKey, jsonEncode(data));
        await HomeWidget.updateWidget(iOSName: 'LeaderboardWidget');
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_boardKey, jsonEncode(data));
      await _channel.invokeMethod<void>('refreshBoard');
    } catch (e) {
      debugPrint('Board widget sync failed: $e');
    }
  }

  /// Corse future da [originId] a [destinationId] nelle prossime [hoursAhead] ore,
  /// considerando orari diurni, festivi e servizi notturni (NT2/NT3 solo se attivi).
  static List<WidgetTrip> upcoming(
    ScheduleRepository repo,
    String originId,
    String destinationId,
    DateTime now,
  ) {
    final planner = JourneyPlanner(repo);
    final limit = now.add(const Duration(hours: hoursAhead));
    final found = <int, WidgetTrip>{};

    void add(DateTime dep, Duration travel) {
      if (dep.isBefore(now) || dep.isAfter(limit)) return;
      found[dep.millisecondsSinceEpoch] = WidgetTrip(dep, dep.add(travel));
    }

    for (var d = -1; d <= hoursAhead ~/ 24 + 1; d++) {
      final base = DateTime(now.year, now.month, now.day + d);

      // Servizio diurno (feriale / sabato / domenica / festivo)
      final dayCal = CalendarResolver.calendarIdFor(CalendarResolver.dayTypeFor(base));
      for (final r in planner.search(
        calendarId: dayCal,
        originId: originId,
        destinationId: destinationId,
        mode: SearchMode.departAfter,
        reference: const TimeOfDay(hour: 0, minute: 0),
      )) {
        add(DateTime(base.year, base.month, base.day, r.departureTime.hour, r.departureTime.minute),
            r.travelTime);
      }

      // Servizi notturni della "notte di" [base]: dalle 12:00 in poi stesso giorno,
      // prima di mezzogiorno il giorno dopo.
      final eve = DateTime(base.year, base.month, base.day, 23, 30);
      final nights = <String>[
        'night',
        if (CalendarResolver.isNightSalouAvailable(eve)) 'night_salou',
        if (CalendarResolver.isNightNt3Available(eve)) 'night_nt3',
      ];
      for (final cal in nights) {
        for (final r in planner.search(
          calendarId: cal,
          originId: originId,
          destinationId: destinationId,
          mode: SearchMode.departAfter,
          reference: const TimeOfDay(hour: 12, minute: 0),
        )) {
          final after = r.departureTime.hour < 12 ? 1 : 0;
          add(
            DateTime(base.year, base.month, base.day + after, r.departureTime.hour,
                r.departureTime.minute),
            r.travelTime,
          );
        }
      }
    }
    final list = found.values.toList()
      ..sort((a, b) => a.departure.compareTo(b.departure));
    return list.take(maxTrips).toList();
  }

  Future<AppLocalizations> _l10n() async {
    final wanted = LocaleController.instance.locale ?? PlatformDispatcher.instance.locale;
    final supported = AppLocalizations.supportedLocales
        .where((l) => l.languageCode == wanted.languageCode);
    return AppLocalizations.delegate.load(supported.isNotEmpty ? supported.first : const Locale('en'));
  }

  Future<void> sync() async {
    if (!_supported) return;
    try {
      final repo = ScheduleRepository.instance;
      if (!repo.isLoaded) return;
      final l = await _l10n();
      final places = MyPlacesController.instance;
      final labels = {
        'inPrefix': l.widgetInPrefix,
        'minSuffix': l.widgetMinSuffix,
        'noTrips': l.widgetNoTrips,
        'setup': l.configureMyRoutesSub,
      };
      final Map<String, dynamic> data;
      if (!places.configured) {
        data = {'configured': false, 'labels': labels, 'theme': themeData()};
      } else {
        final now = DateTime.now();
        final home = repo.stopById(places.homeStopId!);
        final usual = repo.stopById(places.usualStopId!);
        Map<String, dynamic> route(String title, String from, String to) => {
              'title': '$title  ·  ${repo.stopById(from).city} → ${repo.stopById(to).city}',
              'times': [
                for (final t in upcoming(repo, from, to, now))
                  [t.departure.millisecondsSinceEpoch, t.arrival.millisecondsSinceEpoch],
              ],
            };
        data = {
          'configured': true,
          'labels': labels,
          'theme': themeData(),
          'routes': [
            route(l.backHome, usual.id, home.id),
            route(l.goToUsual, home.id, usual.id),
          ],
        };
      }
      if (_ios) {
        await HomeWidget.saveWidgetData<String>(_prefKey, jsonEncode(data));
        await HomeWidget.updateWidget(iOSName: 'NextBusWidget');
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, jsonEncode(data));
      await _channel.invokeMethod<void>('refresh');
    } catch (e) {
      debugPrint('Widget sync failed: $e');
    }
  }
}
