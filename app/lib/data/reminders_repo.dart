/// Bill reminders (see `Reminders` in db.dart and
/// features/reminders/reminder_logic.dart).
library;

import 'package:drift/drift.dart';

import '../core/days.dart';
import '../features/reminders/reminder_logic.dart';
import 'db.dart';

class RemindersRepo {
  RemindersRepo(this._db, {Clock clock = const Clock()}) : _clock = clock;

  final AppDatabase _db;
  final Clock _clock;

  $RemindersTable get _t => _db.reminders;

  SimpleSelectStatement<$RemindersTable, Reminder> _ordered() => _db.select(_t)
    ..orderBy([
      (r) => OrderingTerm.asc(r.nextDue),
      (r) => OrderingTerm.asc(r.name.lower()),
      (r) => OrderingTerm.asc(r.id),
    ]);

  /// Every reminder, the one due longest first.
  Stream<List<Reminder>> watchAll() => _ordered().watch();

  /// Every reminder, once.
  Future<List<Reminder>> all() => _ordered().get();

  /// One reminder, or null.
  Future<Reminder?> get(int id) => (_db.select(_t)..where((r) => r.id.equals(id))).getSingleOrNull();

  /// Adds a reminder; it is first due on the next day that fits (today
  /// counts). Returns its id.
  Future<int> add({
    required int pocketId,
    required int categoryId,
    required String name,
    required int? amount,
    required ReminderRepeat repeat,
    int? weekday,
    int? monthDay,
    required int minuteOfDay,
  }) {
    final now = _clock.now();
    return _db.into(_t).insert(
      RemindersCompanion.insert(
        pocketId: pocketId,
        categoryId: categoryId,
        name: name.trim(),
        amount: Value(amount),
        repeat: repeat.index,
        weekday: Value(repeat == ReminderRepeat.weekly ? weekday : null),
        monthDay: Value(repeat == ReminderRepeat.monthly ? monthDay : null),
        minuteOfDay: Value(minuteOfDay),
        nextDue: firstDueOnOrAfter(_clock.today(), repeat, weekday: weekday, onDay: monthDay),
        createdAt: Value(now),
      ),
    );
  }

  /// Saves every field of [reminder] but its due day. The due day is worked
  /// out again (from today) only when the days it comes on changed, so
  /// correcting the amount of an unpaid bill leaves it due.
  Future<void> update(Reminder reminder) async {
    final old = await get(reminder.id);
    if (old == null) return;
    final sameDays =
        old.repeat == reminder.repeat && old.weekday == reminder.weekday && old.monthDay == reminder.monthDay;
    await (_db.update(_t)..where((r) => r.id.equals(reminder.id))).write(
      RemindersCompanion(
        pocketId: Value(reminder.pocketId),
        categoryId: Value(reminder.categoryId),
        name: Value(reminder.name.trim()),
        amount: Value(reminder.amount),
        repeat: Value(reminder.repeat),
        weekday: Value(reminder.weekday),
        monthDay: Value(reminder.monthDay),
        minuteOfDay: Value(reminder.minuteOfDay),
        nextDue: Value(sameDays ? old.nextDue : firstDueOf(reminder, _clock.today())),
      ),
    );
  }

  /// The bill was paid or skipped: it is next due the time after. Returns
  /// the reminder as it was (for Undo with [setNextDue]) or null when gone.
  Future<Reminder?> markDone(int id) async {
    final old = await get(id);
    if (old == null) return null;
    await setNextDue(id, nextDueAfterDone(old, _clock.today()));
    return old;
  }

  /// Sets the due day (Undo of a skip).
  Future<void> setNextDue(int id, int day) async {
    await (_db.update(_t)..where((r) => r.id.equals(id))).write(RemindersCompanion(nextDue: Value(day)));
  }

  Future<void> delete(int id) async {
    await (_db.delete(_t)..where((r) => r.id.equals(id))).go();
  }
}
