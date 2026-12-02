/// The phone notifications of bill reminders.
///
/// [planNotifications] works out what should be scheduled (plain data, easy
/// to test); a [ReminderNotifications] hands that to the phone. The app uses
/// [LocalReminderNotifications]; tests use a fake.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/days.dart';
import '../core/format.dart';
import '../data/db.dart';

/// One notification to schedule.
@immutable
class NotificationPlan {
  const NotificationPlan({
    required this.id,
    required this.reminderId,
    required this.when,
    required this.daily,
    required this.title,
    required this.body,
  });

  /// The phone's id of the notification (two per reminder).
  final int id;
  final int reminderId;

  /// The first time it shows (local time).
  final DateTime when;

  /// Shown again every day at that time, until it is taken away.
  final bool daily;
  final String title;
  final String body;

  @override
  String toString() => 'NotificationPlan($id, $when${daily ? ', daily' : ''}, "$title", "$body")';
}

/// What every reminder needs scheduled at [now].
///
/// A bill that is not due yet gets "X is due today" at its time on its due
/// day, and from the day after a daily "X is still to pay". A bill that is
/// already due gets only the daily one, from its next time of day. Paying or
/// skipping a bill moves its due day, and the next call replaces all of this.
List<NotificationPlan> planNotifications(
  List<Reminder> reminders, {
  required DateTime now,
  required AmountFormat format,
}) {
  final today = dayFromDate(now);
  final plans = <NotificationPlan>[];
  for (final r in reminders) {
    final usual = r.amount == null ? null : format.format(r.amount!);
    DateTime at(int day) => localDateTimeOfDay(day, hour: r.minuteOfDay ~/ 60, minute: r.minuteOfDay % 60);
    final since = 'Due since ${monthDay(r.nextDue)}.';
    final again = NotificationPlan(
      id: r.id * 2 + 1,
      reminderId: r.id,
      // Set below.
      when: now,
      daily: true,
      title: '${r.name} is still to pay',
      body: usual == null ? '$since Tap Paid when it is done.' : '$since Usually $usual.',
    );
    final dueMoment = at(r.nextDue);
    if (dueMoment.isAfter(now)) {
      plans.add(
        NotificationPlan(
          id: r.id * 2,
          reminderId: r.id,
          when: dueMoment,
          daily: false,
          title: '${r.name} is due today',
          body: usual == null ? 'Tap Paid when it is done.' : 'Usually $usual. Tap Paid to add the expense.',
        ),
      );
      plans.add(_from(again, at(r.nextDue + 1)));
    } else {
      // Already due: remind at its time today if that is still ahead, else
      // from tomorrow.
      final next = at(today).isAfter(now) ? at(today) : at(today + 1);
      plans.add(_from(again, next));
    }
  }
  return plans;
}

NotificationPlan _from(NotificationPlan p, DateTime when) => NotificationPlan(
  id: p.id,
  reminderId: p.reminderId,
  when: when,
  daily: p.daily,
  title: p.title,
  body: p.body,
);

/// What the user did with a notification.
enum ReminderTapAction {
  /// Tapped the notification itself.
  open,

  /// The "Paid" button.
  paid,

  /// The "Skip this time" button.
  skip,
}

@immutable
class ReminderTap {
  const ReminderTap(this.reminderId, this.action);

  final int reminderId;
  final ReminderTapAction action;
}

/// The phone's side of bill reminders.
abstract interface class ReminderNotifications {
  /// Asks the phone to allow notifications (Android 13 and later ask the
  /// user once). False when they are not allowed.
  Future<bool> requestPermission();

  /// Replaces everything scheduled with [plans].
  Future<void> schedule(List<NotificationPlan> plans);

  /// The notification that opened the app from closed, if one did.
  Future<ReminderTap?> launchTap();

  /// Taps on notifications while the app runs.
  Stream<ReminderTap> get taps;
}

/// Shows nothing (tests, and platforms without notifications).
class NoReminderNotifications implements ReminderNotifications {
  const NoReminderNotifications();

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> schedule(List<NotificationPlan> plans) async {}

  @override
  Future<ReminderTap?> launchTap() async => null;

  @override
  Stream<ReminderTap> get taps => const Stream<ReminderTap>.empty();
}

const String _paidAction = 'paid';
const String _skipAction = 'skip';

/// Real notifications through `flutter_local_notifications`. Every call is
/// safe to make where the plugin is missing or refuses: a failure only means
/// no notification, never a broken screen.
class LocalReminderNotifications implements ReminderNotifications {
  LocalReminderNotifications();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final StreamController<ReminderTap> _taps = StreamController<ReminderTap>.broadcast();
  Future<bool>? _ready;

  Future<bool> _init() => _ready ??= () async {
    try {
      tzdata.initializeTimeZones();
      try {
        final zone = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(zone.identifier));
      } on Object {
        // An unknown zone name: UTC instants still fire at the right moment.
      }
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_bill')),
        onDidReceiveNotificationResponse: _onResponse,
      );
      return true;
    } on Object {
      return false;
    }
  }();

  void _onResponse(NotificationResponse response) {
    final tap = _tapOf(response);
    if (tap != null) _taps.add(tap);
  }

  static ReminderTap? _tapOf(NotificationResponse? response) {
    final id = int.tryParse(response?.payload ?? '');
    if (id == null) return null;
    return ReminderTap(id, switch (response?.actionId) {
      _paidAction => ReminderTapAction.paid,
      _skipAction => ReminderTapAction.skip,
      _ => ReminderTapAction.open,
    });
  }

  @override
  Future<bool> requestPermission() async {
    if (!await _init()) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? true;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> schedule(List<NotificationPlan> plans) async {
    if (!await _init()) return;
    try {
      await _plugin.cancelAllPendingNotifications();
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'bills',
          'Bill reminders',
          channelDescription: 'A bill that is due, every day until it is paid',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          actions: [
            AndroidNotificationAction(_paidAction, 'Paid', showsUserInterface: true),
            AndroidNotificationAction(_skipAction, 'Skip this time', showsUserInterface: true),
          ],
        ),
      );
      for (final p in plans) {
        await _plugin.zonedSchedule(
          id: p.id,
          title: p.title,
          body: p.body,
          scheduledDate: tz.TZDateTime.from(p.when, tz.local),
          notificationDetails: details,
          // Within a few minutes of the time is fine for a bill, and it needs
          // no "alarms and reminders" permission.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: '${p.reminderId}',
          matchDateTimeComponents: p.daily ? DateTimeComponents.time : null,
        );
      }
    } on Object {
      // Not allowed, or no plugin here: the app's own "Bills to pay" card
      // still shows what is due.
    }
  }

  @override
  Future<ReminderTap?> launchTap() async {
    if (!await _init()) return null;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details == null || !details.didNotificationLaunchApp) return null;
      return _tapOf(details.notificationResponse);
    } on Object {
      return null;
    }
  }

  @override
  Stream<ReminderTap> get taps => _taps.stream;
}
