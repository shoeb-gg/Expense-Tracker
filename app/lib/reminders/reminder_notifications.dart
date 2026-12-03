/// The phone notifications of bill reminders.
///
/// [planNotifications] works out what should be scheduled, and
/// [notificationChanges] what that changes on the phone (both plain data,
/// easy to test); a [ReminderNotifications] hands it to the phone. The app
/// uses [LocalReminderNotifications]; tests use a fake.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
// The table of the years around now: a quarter of the full one, and the
// same local times for every zone (test/reminders/time_zone_table_test.dart).
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/days.dart';
import '../core/format.dart';
import '../data/db.dart';

/// How many days of notifications each reminder has scheduled ahead.
///
/// The phone cannot start a daily notification on a later day (asked for
/// one "every day from the 26th", it starts at the next time of day), so
/// every day gets its own. Each start of the app, and each time it comes
/// back, schedules ahead again: they only run out when the app has not been
/// opened for this long.
const int reminderDaysAhead = 14;

/// The ids one reminder uses: one per day ahead, with room to spare.
const int _idsPerReminder = 16;

/// The most notifications scheduled at once. Android lets an app hold 500
/// alarms; past this the soonest are kept and the rest wait for a later sync.
const int _mostPlans = 400;

/// One notification to schedule.
@immutable
class NotificationPlan {
  const NotificationPlan({
    required this.id,
    required this.reminderId,
    required this.when,
    required this.first,
    required this.title,
    required this.body,
  });

  /// The phone's id of the notification: one per reminder and day.
  final int id;
  final int reminderId;

  /// When it shows (local time).
  final DateTime when;

  /// "X is due today", on the due day. The others say "X is still to pay".
  final bool first;
  final String title;
  final String body;

  @override
  String toString() => 'NotificationPlan($id, $when, "$title", "$body")';
}

/// What every reminder needs scheduled at [now]: one notification a day
/// for [reminderDaysAhead] days.
///
/// A bill that is not due yet gets "X is due today" at its time on its due
/// day, then "X is still to pay" on each day after. A bill that is already
/// due gets "X is still to pay" from its time today when that is still
/// ahead, else from tomorrow. Paying or skipping a bill moves its due day,
/// and the next call plans from there.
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
    final notDueYet = at(r.nextDue).isAfter(now);
    final start = notDueYet
        ? r.nextDue
        : at(today).isAfter(now)
        ? today
        : today + 1;
    for (var day = start; day < start + reminderDaysAhead; day++) {
      final first = notDueYet && day == r.nextDue;
      plans.add(
        NotificationPlan(
          // The same day keeps its id from one sync to the next.
          id: r.id * _idsPerReminder + day % _idsPerReminder,
          reminderId: r.id,
          when: at(day),
          first: first,
          title: first ? '${r.name} is due today' : '${r.name} is still to pay',
          body: first
              ? (usual == null ? 'Tap Paid when it is done.' : 'Usually $usual. Tap Paid to add the expense.')
              : (usual == null ? '$since Tap Paid when it is done.' : '$since Usually $usual.'),
        ),
      );
    }
  }
  if (plans.length <= _mostPlans) return plans;
  // Too many for the phone: the soonest (a reminder's own stay in order).
  final soonest = [...plans]..sort((a, b) => a.when.compareTo(b.when));
  return soonest.sublist(0, _mostPlans);
}

/// A notification the phone holds: waiting for its time, or on screen.
@immutable
class HeldNotification {
  const HeldNotification({required this.id, this.title, this.body, this.payload});

  final int id;
  final String? title;
  final String? body;
  final String? payload;
}

/// What a sync does to the phone.
@immutable
class NotificationChanges {
  const NotificationChanges({required this.remove, required this.schedule});

  /// The ids to take away: off the screen when shown, and no longer waiting.
  final List<int> remove;

  /// What to schedule: new, or not as the phone has it.
  final List<NotificationPlan> schedule;
}

/// What a notification carries: its reminder's id, then its moment (in
/// minutes) and an "x" when the phone was asked to be exact.
/// [notificationChanges] compares it, so a change of any of these schedules
/// the notification again.
String notificationPayload(NotificationPlan p, {required bool exact}) =>
    '${p.reminderId} o${p.when.millisecondsSinceEpoch ~/ 60000}${exact ? 'x' : ''}';

/// The reminder a notification's payload names (version 1.2.0 wrote only
/// the id); null when it names none.
int? reminderOfPayload(String? payload) => int.tryParse((payload ?? '').split(' ').first);

/// The moment a notification's payload names; null when it names none.
DateTime? _momentOfPayload(String? payload) {
  final parts = (payload ?? '').split(' ');
  if (parts.length < 2 || !parts[1].startsWith('o')) return null;
  final minutes = int.tryParse(parts[1].substring(1).replaceAll('x', ''));
  return minutes == null ? null : DateTime.fromMillisecondsSinceEpoch(minutes * 60000);
}

/// How to get the phone from what it holds ([waiting] for its time, and
/// [shown] on screen) to [plans], touching nothing that is already right.
///
/// Leaving things alone matters: the phone may show a notification some
/// time after its moment (up to an hour on some phones), and scheduling
/// everything again at that point, which only takes the app coming back to
/// the screen, would lose today's.
///
/// - Waiting as planned: left alone.
/// - Waiting, its moment has come, and its bill is still due: left alone,
///   the phone is about to show it.
/// - On screen for a bill that is no longer due (paid, skipped, deleted):
///   taken away.
NotificationChanges notificationChanges({
  required List<NotificationPlan> plans,
  required List<HeldNotification> waiting,
  required List<HeldNotification> shown,
  required DateTime now,
  required bool exact,
}) {
  final planned = {for (final p in plans) p.id};
  // A bill that is due has plans and no "due today" among them.
  final ahead = {
    for (final p in plans)
      if (p.first) p.reminderId,
  };
  final due = {
    for (final p in plans)
      if (!ahead.contains(p.reminderId)) p.reminderId,
  };
  bool billIsDue(HeldNotification n) => due.contains(reminderOfPayload(n.payload));
  bool momentCame(HeldNotification n) {
    final moment = _momentOfPayload(n.payload);
    return moment != null && !moment.isAfter(now);
  }

  final remove = <int>{
    for (final n in shown)
      if (!billIsDue(n)) n.id,
    for (final n in waiting)
      if (!planned.contains(n.id) && !(billIsDue(n) && momentCame(n))) n.id,
  };
  final held = {
    for (final n in waiting)
      if (!remove.contains(n.id)) n.id: n,
  };
  bool asPlanned(NotificationPlan p) {
    final n = held[p.id];
    return n != null && n.title == p.title && n.body == p.body && n.payload == notificationPayload(p, exact: exact);
  }

  return NotificationChanges(
    remove: remove.toList(),
    schedule: [
      for (final p in plans)
        if (!asPlanned(p)) p,
    ],
  );
}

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

  /// Brings the phone to [plans]: what is already as planned stays as it
  /// is, the rest is scheduled or taken away.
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
    final id = reminderOfPayload(response?.payload);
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
      // On time when the phone allows exact alarms (it does without asking
      // on Android 13 and later); else within the hour after.
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      var exact = false;
      try {
        exact = await android?.canScheduleExactNotifications() ?? false;
      } on Object {
        // Not known: the phone's own timing.
      }
      var shown = const <HeldNotification>[];
      try {
        shown = [
          for (final n in await _plugin.getActiveNotifications())
            if (n.id != null) HeldNotification(id: n.id!, title: n.title, body: n.body, payload: n.payload),
        ];
      } on Object {
        // Not known: nothing on screen is taken away.
      }
      final changes = notificationChanges(
        plans: plans,
        waiting: [
          for (final n in await _plugin.pendingNotificationRequests())
            HeldNotification(id: n.id, title: n.title, body: n.body, payload: n.payload),
        ],
        shown: shown,
        now: DateTime.now(),
        exact: exact,
      );
      for (final id in changes.remove) {
        await _plugin.cancel(id: id);
      }
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'bills',
          'Bill reminders',
          channelDescription: 'A bill that is due, every day until it is paid',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          // Each day has its own notification: yesterday's leaves the screen
          // before today's comes, so a bill never shows twice.
          timeoutAfter: 23 * 60 * 60 * 1000,
          actions: [
            AndroidNotificationAction(_paidAction, 'Paid', showsUserInterface: true),
            AndroidNotificationAction(_skipAction, 'Skip this time', showsUserInterface: true),
          ],
        ),
      );
      for (final p in changes.schedule) {
        try {
          await _plugin.zonedSchedule(
            id: p.id,
            title: p.title,
            body: p.body,
            scheduledDate: tz.TZDateTime.from(p.when, tz.local),
            notificationDetails: details,
            androidScheduleMode: exact
                ? AndroidScheduleMode.exactAllowWhileIdle
                : AndroidScheduleMode.inexactAllowWhileIdle,
            payload: notificationPayload(p, exact: exact),
          );
        } on Object {
          // This one could not be set (its moment has just passed, say):
          // the others still are.
        }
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
