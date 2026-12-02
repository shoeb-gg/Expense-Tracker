/// Bill reminders: the list, what is due, and the actions on them.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db.dart';
import '../data/reminders_repo.dart';
import '../features/reminders/reminder_logic.dart';
import '../reminders/reminder_notifications.dart';
import 'providers.dart';

final remindersRepoProvider = Provider<RemindersRepo>(
  (ref) => RemindersRepo(ref.watch(databaseProvider), clock: ref.watch(clockProvider)),
);

/// The phone's notifications. Tests override it with a fake.
final reminderNotificationsProvider = Provider<ReminderNotifications>((ref) => LocalReminderNotifications());

/// Every reminder, the one due longest first.
final remindersProvider = StreamProvider<List<Reminder>>((ref) => ref.watch(remindersRepoProvider).watchAll());

/// The reminders that are due today or earlier and not yet paid or skipped.
final dueRemindersProvider = Provider<List<Reminder>>((ref) {
  final today = ref.watch(todayProvider);
  return [
    for (final r in ref.watch(remindersProvider).value ?? const <Reminder>[])
      if (isDue(r, today)) r,
  ];
});

/// The reminders that are not due yet, the soonest first.
final upcomingRemindersProvider = Provider<List<Reminder>>((ref) {
  final today = ref.watch(todayProvider);
  return [
    for (final r in ref.watch(remindersProvider).value ?? const <Reminder>[])
      if (!isDue(r, today)) r,
  ];
});

/// One reminder by id (null once deleted, or while loading).
final reminderProvider = Provider.family<Reminder?, int>((ref, id) {
  for (final r in ref.watch(remindersProvider).value ?? const <Reminder>[]) {
    if (r.id == id) return r;
  }
  return null;
});

final reminderActionsProvider = Provider<ReminderActions>(ReminderActions.new);

class ReminderActions {
  ReminderActions(this._ref);

  final Ref _ref;
  Future<void> _queue = Future<void>.value();

  /// Tells the phone what to show and when, from the reminders as they are
  /// now. Called at start, when the app comes back, and after every change.
  /// Calls run one after another, never across each other.
  Future<void> syncNotifications() {
    return _queue = _queue.then((_) => _sync(), onError: (Object _) => _sync());
  }

  Future<void> _sync() async {
    final reminders = await _ref.read(remindersRepoProvider).all();
    await _ref.read(reminderNotificationsProvider).schedule(
      planNotifications(
        reminders,
        now: _ref.read(clockProvider).now(),
        format: _ref.read(amountFormatProvider),
      ),
    );
  }

  /// The bill is dealt with (paid, or skipped this time): it is next due the
  /// time after. Returns the reminder as it was, or null when it is gone.
  Future<Reminder?> markDone(int id) async {
    final before = await _ref.read(remindersRepoProvider).markDone(id);
    await syncNotifications();
    return before;
  }

  /// Undo of [markDone]: due again as [before] was.
  Future<void> undoDone(Reminder before) async {
    await _ref.read(remindersRepoProvider).setNextDue(before.id, before.nextDue);
    await syncNotifications();
  }
}
