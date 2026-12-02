import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/data/categories_repo.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/data/pockets_repo.dart';
import 'package:spill_the_bills/data/reminders_repo.dart';
import 'package:spill_the_bills/features/reminders/reminder_logic.dart';

import '../support/test_db.dart';

void main() {
  group('when a bill is due', () {
    // 18 Oct 2026 is a Sunday.
    final sun18 = dayOf(2026, 10, 18);

    test('daily: today', () {
      expect(firstDueOnOrAfter(sun18, ReminderRepeat.daily), sun18);
    });

    test('weekly: the next such weekday, today included', () {
      expect(firstDueOnOrAfter(sun18, ReminderRepeat.weekly, weekday: 7), sun18);
      expect(firstDueOnOrAfter(sun18, ReminderRepeat.weekly, weekday: 5), dayOf(2026, 10, 23));
      expect(firstDueOnOrAfter(sun18, ReminderRepeat.weekly, weekday: 1), dayOf(2026, 10, 19));
    });

    test('monthly: this month when the day is still ahead, else the next', () {
      expect(firstDueOnOrAfter(sun18, ReminderRepeat.monthly, onDay: 18), sun18);
      expect(firstDueOnOrAfter(sun18, ReminderRepeat.monthly, onDay: 25), dayOf(2026, 10, 25));
      expect(firstDueOnOrAfter(sun18, ReminderRepeat.monthly, onDay: 5), dayOf(2026, 11, 5));
      // Over the year end.
      expect(firstDueOnOrAfter(dayOf(2026, 12, 20), ReminderRepeat.monthly, onDay: 5), dayOf(2027, 1, 5));
    });

    test('monthly on the 31st: a shorter month uses its last day', () {
      expect(firstDueOnOrAfter(dayOf(2027, 2, 1), ReminderRepeat.monthly, onDay: 31), dayOf(2027, 2, 28));
      expect(firstDueOnOrAfter(dayOf(2026, 11, 1), ReminderRepeat.monthly, onDay: 31), dayOf(2026, 11, 30));
      expect(firstDueOnOrAfter(dayOf(2028, 2, 10), ReminderRepeat.monthly, onDay: 30), dayOf(2028, 2, 29));
    });
  });

  group('the words', () {
    test('ordinals', () {
      expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 31].map(ordinal).toList(), [
        '1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '22nd', '23rd', '31st', //
      ]);
    });

    test('time of the notification', () {
      expect(timeLabel(540), '9:00 AM');
      expect(timeLabel(0), '12:00 AM');
      expect(timeLabel(20 * 60 + 30), '8:30 PM');
    });

    test('when a bill comes next', () {
      final today = dayOf(2026, 10, 18);
      expect(nextLabel(today + 1, today), 'Tomorrow');
      expect(nextLabel(dayOf(2026, 10, 23), today), 'Fri');
      expect(nextLabel(dayOf(2026, 10, 25), today), 'Oct 25');
      expect(nextLabel(dayOf(2027, 1, 5), today), 'Jan 5, 2027');
    });
  });

  group('RemindersRepo', () {
    late AppDatabase db;
    late int pocket;
    late int electric;
    var now = DateTime(2026, 10, 18, 10, 18);

    RemindersRepo repo() => RemindersRepo(db, clock: Clock.fixed(now));

    setUp(() async {
      db = openTestDatabase();
      now = DateTime(2026, 10, 18, 10, 18);
      pocket = (await PocketsRepo(db).defaultPocket()).id;
      electric = (await CategoriesRepo(db).all()).firstWhere((c) => c.name == 'Electric Bill').id;
    });
    tearDown(() => db.close());

    Future<int> addMonthly(int day) => repo().add(
      pocketId: pocket,
      categoryId: electric,
      name: 'Electric Bill',
      amount: 676500,
      repeat: ReminderRepeat.monthly,
      monthDay: day,
      minuteOfDay: 540,
    );

    test('a new reminder is first due on its next day; today counts', () async {
      final r = (await repo().get(await addMonthly(18)))!;
      expect(r.nextDue, dayOf(2026, 10, 18));
      expect(isDue(r, dayOf(2026, 10, 18)), isTrue);
      expect(dueLabel(r, dayOf(2026, 10, 18)), 'Due today');
      expect(scheduleLabel(r), 'Every month on the 18th');
      final later = (await repo().get(await addMonthly(25)))!;
      expect(isDue(later, dayOf(2026, 10, 18)), isFalse);
    });

    test('it stays due, and says how late, until it is marked done', () async {
      final id = await addMonthly(18);
      now = DateTime(2026, 10, 21, 8);
      final r = (await repo().get(id))!;
      expect(isDue(r, Clock.fixed(now).today()), isTrue);
      expect(dueLabel(r, Clock.fixed(now).today()), '3 days late');

      await repo().markDone(id);
      expect((await repo().get(id))!.nextDue, dayOf(2026, 11, 18));
    });

    test('paid more than a turn late: only the turn after today becomes due', () async {
      final id = await addMonthly(18);
      now = DateTime(2026, 11, 20, 8);
      await repo().markDone(id);
      expect((await repo().get(id))!.nextDue, dayOf(2026, 12, 18));
    });

    test('a daily one paid today is due again tomorrow', () async {
      final id = await repo().add(
        pocketId: pocket,
        categoryId: electric,
        name: 'Milk',
        amount: null,
        repeat: ReminderRepeat.daily,
        minuteOfDay: 480,
      );
      await repo().markDone(id);
      expect((await repo().get(id))!.nextDue, dayOf(2026, 10, 19));
      expect(scheduleLabel((await repo().get(id))!), 'Every day');
    });

    test('editing the amount keeps an unpaid bill due; new days start over', () async {
      final id = await addMonthly(18);
      now = DateTime(2026, 10, 20, 8);
      final r = (await repo().get(id))!;
      await repo().update(r.copyWith(amount: const Value(700000), name: 'Electricity'));
      var saved = (await repo().get(id))!;
      expect(saved.nextDue, dayOf(2026, 10, 18), reason: 'still due');
      expect(saved.amount, 700000);
      expect(saved.name, 'Electricity');

      await repo().update(saved.copyWith(monthDay: const Value(25)));
      saved = (await repo().get(id))!;
      expect(saved.nextDue, dayOf(2026, 10, 25));
    });

    test('undo of a skip puts the due day back', () async {
      final id = await addMonthly(18);
      final before = await repo().markDone(id);
      await repo().setNextDue(id, before!.nextDue);
      expect((await repo().get(id))!.nextDue, dayOf(2026, 10, 18));
    });

    test('deleting a category moves its reminders to Miscellaneous', () async {
      final id = await addMonthly(18);
      await CategoriesRepo(db).delete(electric);
      final misc = (await CategoriesRepo(db).all()).firstWhere((c) => c.isMisc).id;
      expect((await repo().get(id))!.categoryId, misc);
    });

    test('deleting a pocket deletes its reminders', () async {
      final other = await PocketsRepo(db).add(name: 'Business', emoji: 'B');
      final id = await repo().add(
        pocketId: other,
        categoryId: electric,
        name: 'Office power',
        amount: null,
        repeat: ReminderRepeat.weekly,
        weekday: 5,
        minuteOfDay: 540,
      );
      expect((await repo().get(id))!.nextDue, dayOf(2026, 10, 23));
      expect(scheduleLabel((await repo().get(id))!), 'Every Friday');
      await PocketsRepo(db).delete(other);
      expect(await repo().get(id), isNull);
    });
  });
}
