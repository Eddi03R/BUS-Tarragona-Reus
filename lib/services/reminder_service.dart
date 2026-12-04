import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

enum ReminderResult { ok, denied, tooLate, error }

/// Promemoria "il tuo bus parte tra x minuti": notifiche locali programmate sulla
/// partenza di una corsa (una volta sola). Non disponibili sul sito.
class ReminderService {
  ReminderService._();
  static final instance = ReminderService._();

  static bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  // Gli orari sono quelli della linea: si programma sull'ora di Tarragona, ovunque sia il telefono.
  late final tz.Location _loc;

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    _loc = tz.getLocation('Europe/Madrid');
    await _plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
          requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
    ));
    _ready = true;
  }

  /// Id stabile della corsa: stesso minuto di partenza + stesse fermate = stesso id.
  static int idFor(DateTime departure, String originId, String destinationId) {
    final h = '$originId>$destinationId'.codeUnits.fold<int>(7, (a, b) => (a * 31 + b) & 0xFFFFF);
    final minute = DateTime.utc(departure.year, departure.month, departure.day, departure.hour, departure.minute)
        .millisecondsSinceEpoch ~/ 60000;
    return (minute ^ h) & 0x7FFFFFFF;
  }

  Future<bool> isActive(int id) async {
    if (!supported) return false;
    try {
      await _init();
      return (await _plugin.pendingNotificationRequests()).any((r) => r.id == id);
    } catch (_) {
      return false;
    }
  }

  Future<bool> _allowed() async {
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  /// [departure] è l'ora locale di Tarragona (anno/mese/giorno/ora/minuto).
  Future<ReminderResult> set({
    required int id,
    required DateTime departure,
    required int minutesBefore,
    required String title,
    required String body,
    required String channelName,
  }) async {
    try {
      await _init();
      if (!await _allowed()) return ReminderResult.denied;
      final when = tz.TZDateTime(_loc, departure.year, departure.month, departure.day, departure.hour,
              departure.minute)
          .subtract(Duration(minutes: minutesBefore));
      if (!when.isAfter(tz.TZDateTime.now(_loc))) return ReminderResult.tooLate;
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      // Allarme esatto solo se l'utente lo consente; altrimenti la notifica può slittare di qualche minuto.
      final exact = await android?.canScheduleExactNotifications() ?? true;
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        when,
        NotificationDetails(
          android: AndroidNotificationDetails('trip_reminders', channelName,
              importance: Importance.high, priority: Priority.high),
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode:
            exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return ReminderResult.ok;
    } catch (_) {
      return ReminderResult.error;
    }
  }

  Future<void> cancel(int id) async {
    try {
      await _init();
      await _plugin.cancel(id);
    } catch (_) {}
  }
}
