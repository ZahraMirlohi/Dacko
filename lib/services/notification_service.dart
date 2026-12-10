// lib/services/notification_service.dart
//
// یادآور روزانهٔ عادت‌ها (اعلان محلی). با تنظیمات «اعلان‌ها» و «یادآوری عادت‌ها» کنترل می‌شود
// و ساعتش را کاربر تعیین می‌کند. روی وب کاری نمی‌کند (بدون خطا).

import '/core/logging/app_logger.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../l10n/app_strings.dart';
import '../providers/settings_provider.dart';
import 'local_storage_service.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const String _kHour = 'reminder_hour';
  static const String _kMinute = 'reminder_minute';
  static const int _dailyId = 1001;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  bool get _supported => !kIsWeb;

  Future<void> init() async {
    if (!_supported || _ready) return;
    try {
      tzdata.initializeTimeZones();
      try {
        final name = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(name));
      } catch (err, stk) {
        Log.w('notification', 'init ignored error', error: err, stack: stk);
        tz.setLocalLocation(tz.getLocation('Asia/Tehran'));
      }
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const ios = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(
        const InitializationSettings(android: android, iOS: ios),
      );
      _ready = true;
    } catch (e, stk) {
      Log.e('notification', 'NotificationService init failed: $e', error: e, stack: stk);
    }
  }

  Future<TimeOfDayLite> reminderTime() async {
    try {
      final p = await SharedPreferences.getInstance();
      return TimeOfDayLite(p.getInt(_kHour) ?? 20, p.getInt(_kMinute) ?? 0);
    } catch (err, stk) {
      Log.w('notification', 'reminderTime ignored error', error: err, stack: stk);
      return const TimeOfDayLite(20, 0);
    }
  }

  Future<void> setReminderTime(int hour, int minute) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_kHour, hour);
      await p.setInt(_kMinute, minute);
    } catch (err, stk) { Log.w('notification', 'setReminderTime ignored error', error: err, stack: stk); }
    await reschedule();
  }

  /// درخواست اجازه (اندروید ۱۳+ و iOS). false یعنی کاربر نداد.
  Future<bool> requestPermission() async {
    if (!_supported) return false;
    await init();
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final a = await android?.requestNotificationsPermission();
      final i = await ios?.requestPermissions(alert: true, sound: true);
      return (a ?? i ?? true);
    } catch (err, stk) {
      Log.w('notification', 'requestPermission ignored error', error: err, stack: stk);
      return false;
    }
  }

  Timer? _debounce;

  /// چند ذخیرهٔ پشت‌سرهم یک بار زمان‌بندی را تازه می‌کند
  void refreshSoon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 1), () => reschedule());
  }

  static const int _streakId = 1002;
  static const String _kDone = 'notif_done_today';

  String _todayKey() {
    final n = DateTime.now();
    return '${n.year}-${n.month}-${n.day}';
  }

  // عادت‌هایی که امروز تیک خورده‌اند؛ یادآورِ امروزشان نباید بیاید
  Future<Set<String>> _doneToday() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getStringList(_kDone) ?? const [];
      if (raw.isEmpty || raw.first != _todayKey()) return {};
      return raw.skip(1).toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveDone(Set<String> ids) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_kDone, [_todayKey(), ...ids]);
    } catch (e, stk) {
      Log.w('notif', '_saveDone failed', error: e, stack: stk);
    }
  }

  /// با هر تیک یا برداشتن تیک صدا زده می‌شود؛ یادآورها بی‌صدا دوباره چیده می‌شوند
  Future<void> setHabitDoneToday(String habitId, bool done) async {
    final ids = await _doneToday();
    if (done ? !ids.add(habitId) : !ids.remove(habitId)) return;
    await _saveDone(ids);
    refreshSoon();
  }

  /// همگام‌سازی با وضعیت واقعی امروز (مثلاً تیک زده‌شده روی دستگاه دیگر)
  Future<void> replaceDoneToday(Set<String> ids) async {
    final old = await _doneToday();
    if (old.length == ids.length && old.containsAll(ids)) return;
    await _saveDone(ids);
    refreshSoon();
  }
  static const int _habitBase = 10000; // 10000..10199 برای یادآور عادت‌ها

  /// بر اساس تنظیمات فعلی، یادآورها را می‌گذارد یا برمی‌دارد.
  /// اعلان‌ها را سیستم‌عامل زمان‌بندی می‌کند، پس با برنامهٔ بسته هم می‌رسند.
  Future<void> reschedule() async {
    if (!_supported) return;
    await init();
    if (!_ready) return;
    try {
      await _plugin.cancel(_dailyId);
      await _plugin.cancel(_streakId); // هشدار استریک حذف شده؛ برای نصب‌های قدیمی پاک می‌شود
      await _plugin.cancel(_morningId);
      for (var i = 0; i < 200; i++) {
        await _plugin.cancel(_habitBase + i);
      }
      final settings = SettingsProvider.current;
      if (settings == null || !settings.notificationsEnabled) return;

      final lang = settings.language;
      final now = tz.TZDateTime.now(tz.local);
      final done = await _doneToday();
      final todays = LocalStorageService()
          .getHabits()
          .where((h) => h.isActive && h.shouldDoOnDate(DateTime(now.year, now.month, now.day)))
          .toList();
      // با یک تیک (یا نبودن عادتِ امروز) یادآورهای صبح و شب امروز لازم نیست
      final skipToday = done.isNotEmpty || todays.isEmpty;

      if (settings.notifHabits) {
        final t = await reminderTime();
        await _scheduleDaily(_morningId, lang, 'notif.morning', 8, 0, now, skipToday, 'daily_reminder');
        await _scheduleDaily(_dailyId, lang, 'notif.evening', t.hour, t.minute, now, skipToday, 'daily_reminder');
        await _scheduleHabitReminders(lang, now, done);
      }
    } catch (e, stk) {
      Log.e('notification', 'NotificationService schedule failed: $e', error: e, stack: stk);
    }
  }

  static const int _morningId = 1003;

  Future<void> _scheduleDaily(int id, String lang, String base, int hour, int minute,
      tz.TZDateTime now, bool skipToday, String channel) async {
    var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!when.isAfter(now) || skipToday) when = when.add(const Duration(days: 1));
    await _plugin.zonedSchedule(
      id,
      AppStrings.t(lang, 'notif.title'),
      AppStrings.v(lang, base),
      when,
      _details(channel, AppStrings.t(lang, 'notif.channel')),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  // یادآور ساعتی هر عادت برای ۷ روز آینده؛ با هر بار باز شدن برنامه تازه می‌شود
  Future<void> _scheduleHabitReminders(
      String lang, tz.TZDateTime now, Set<String> done) async {
    var id = _habitBase;
    final habits = LocalStorageService().getHabits();
    for (final h in habits) {
      for (final r in h.reminders.where((r) => r.isEnabled)) {
        for (var d = 0; d < 7 && id < _habitBase + 200; d++) {
          final day = now.add(Duration(days: d));
          if (!h.shouldDoOnDate(DateTime(day.year, day.month, day.day))) continue;
          if (d == 0 && done.contains(h.id)) continue; // امروز انجام شده
          final when = tz.TZDateTime(
              tz.local, day.year, day.month, day.day, r.hour, r.minute);
          if (!when.isAfter(now)) continue;
          await _plugin.zonedSchedule(
            id++,
            h.title,
            AppStrings.v(lang, 'notif.habitBody'),
            when,
            _details('habit_reminders', AppStrings.t(lang, 'notif.habitChannel')),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
      }
    }
  }

  NotificationDetails _details(String channel, String name) => NotificationDetails(
        android: AndroidNotificationDetails(channel, name,
            importance: Importance.high, priority: Priority.high),
        iOS: const DarwinNotificationDetails(),
      );

  /// اعلان فوری (درخواست جدید، پیام، ...)
  Future<void> showNow(int id, String title, String body,
      {String channel = 'general', String channelName = 'Dacko'}) async {
    if (!_supported) return;
    await init();
    if (!_ready) return;
    try {
      await _plugin.show(id, title, body, _details(channel, channelName));
    } catch (err, stk) { Log.w('notification', 'showNow ignored error', error: err, stack: stk); }
  }

  /// اعلان یک‌بارهٔ زمان‌دار (پایان تایمر، هشدار استریک)
  Future<void> scheduleOnce(int id, DateTime at, String title, String body,
      {String channel = 'general', String channelName = 'Dacko'}) async {
    if (!_supported) return;
    await init();
    if (!_ready) return;
    try {
      final when = tz.TZDateTime.from(at, tz.local);
      if (!when.isAfter(tz.TZDateTime.now(tz.local))) return;
      await _plugin.zonedSchedule(id, title, body, when,
          _details(channel, channelName),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime);
    } catch (err, stk) { Log.w('notification', 'scheduleOnce ignored error', error: err, stack: stk); }
  }

  /// هشدار مثل ساعت گوشی: با صفحهٔ خاموش و برنامهٔ بسته هم می‌رسد، با صدای آلارم و تکرار تا بسته شدن
  Future<void> scheduleAlarm(int id, DateTime at, String title, String body) async {
    if (!_supported) return;
    await init();
    if (!_ready) return;
    final when = tz.TZDateTime.from(at, tz.local);
    if (!when.isAfter(tz.TZDateTime.now(tz.local))) return;
    final st = SettingsProvider.current;
    if (st != null && !st.notifTimer) return; // کاربر هشدار پایان تایمر را خاموش کرده
    final sound = st?.timerSound ?? true;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        sound ? 'timer_alarm_v1' : 'timer_alarm_silent_v1', // کانال بعد از ساخته شدن قابل تغییر نیست
        sound ? 'Timer alarm' : 'Timer alarm (silent)',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        fullScreenIntent: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        playSound: sound,
        enableVibration: true,
        vibrationPattern: Int64List.fromList([0, 800, 400, 800, 400, 800]),
        additionalFlags: sound ? Int32List.fromList([4]) : null, // FLAG_INSISTENT: صدا تا بسته شدن تکرار شود
        autoCancel: true,
        visibility: NotificationVisibility.public,
      ),
      iOS: const DarwinNotificationDetails(
          presentSound: true, interruptionLevel: InterruptionLevel.timeSensitive),
    );
    Future<void> go(AndroidScheduleMode mode) => _plugin.zonedSchedule(
          id, title, body, when, details,
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
    try {
      await go(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (err, stk) {
      Log.w('notification', 'exact alarm refused, falling back', error: err, stack: stk);
      try {
        await go(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (e2, s2) {
        Log.w('notification', 'scheduleAlarm failed', error: e2, stack: s2);
      }
    }
  }

  Future<void> cancel(int id) async {
    if (!_supported || !_ready) return;
    try {
      await _plugin.cancel(id);
    } catch (err, stk) { Log.w('notification', 'cancel ignored error', error: err, stack: stk); }
  }

  Future<void> cancelAll() async {
    if (!_supported || !_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (err, stk) { Log.w('notification', 'cancelAll ignored error', error: err, stack: stk); }
  }
}

class TimeOfDayLite {
  final int hour;
  final int minute;
  const TimeOfDayLite(this.hour, this.minute);
}
