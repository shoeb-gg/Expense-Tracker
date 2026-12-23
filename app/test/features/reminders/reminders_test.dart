import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/core/format.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/data/expenses_repo.dart';
import 'package:spill_the_bills/data/pockets_repo.dart';
import 'package:spill_the_bills/data/reminders_repo.dart';
import 'package:spill_the_bills/features/add/add_screen.dart';
import 'package:spill_the_bills/features/home/home_screen.dart';
import 'package:spill_the_bills/features/home/home_state.dart';
import 'package:spill_the_bills/features/reminders/reminder_form_screen.dart';
import 'package:spill_the_bills/features/reminders/reminder_logic.dart';
import 'package:spill_the_bills/features/reminders/reminder_parts.dart';
import 'package:spill_the_bills/features/reminders/reminders_screen.dart';
import 'package:spill_the_bills/reminders/reminder_notifications.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/state/providers.dart';
import 'package:spill_the_bills/state/reminders.dart';
import 'package:spill_the_bills/widgets/kit.dart';

import '../../support/add_support.dart';
import '../../support/board.dart';
import '../../support/nav.dart';
import '../../support/reminder_samples.dart';
import '../../support/sample_data.dart';
import '../../support/shots.dart';
import '../../support/test_db.dart';
import '../../support/text_cut.dart';

Reminder _bill({
  int id = 1,
  String name = 'Electric Bill',
  int? amount = 676500,
  required int nextDue,
  int minuteOfDay = 540,
}) => Reminder(
  id: id,
  pocketId: 1,
  categoryId: 6,
  name: name,
  amount: amount,
  repeat: ReminderRepeat.monthly.index,
  monthDay: 18,
  minuteOfDay: minuteOfDay,
  nextDue: nextDue,
  createdAt: DateTime(2026, 10, 1),
);

/// The reminders, with [get] (outside [markDone]) held until [gate] opens
/// (when there is one).
class _SlowReminders extends RemindersRepo {
  _SlowReminders(super.db) : super(clock: Clock.fixed(mockupNow));

  Completer<void>? gate;
  bool _marking = false;

  @override
  Future<Reminder?> markDone(int id) async {
    _marking = true;
    try {
      return await super.markDone(id);
    } finally {
      _marking = false;
    }
  }

  @override
  Future<Reminder?> get(int id) async {
    if (!_marking) await gate?.future;
    return super.get(id);
  }
}

/// The phone as a sync sees it: what waits for its time, and what is on
/// screen.
class _Phone {
  final Map<int, HeldNotification> waiting = {};
  final Map<int, HeldNotification> shown = {};

  /// A sync: works out the changes and makes them, as the app does.
  NotificationChanges sync(List<NotificationPlan> plans, DateTime now, {bool exact = true}) {
    final changes = notificationChanges(
      plans: plans,
      waiting: waiting.values.toList(),
      shown: shown.values.toList(),
      now: now,
      exact: exact,
    );
    for (final id in changes.remove) {
      waiting.remove(id);
      shown.remove(id);
    }
    for (final p in changes.schedule) {
      waiting[p.id] = HeldNotification(
        id: p.id,
        title: p.title,
        body: p.body,
        payload: notificationPayload(p, exact: exact),
      );
    }
    return changes;
  }

  /// The phone shows what was waiting for [when].
  void show(DateTime when) {
    final mark = ' o${when.millisecondsSinceEpoch ~/ 60000}';
    final ids = [
      for (final w in waiting.values)
        if (w.payload!.contains(mark)) w.id,
    ];
    expect(ids, hasLength(1), reason: 'one notification waits for $when');
    shown[ids.single] = waiting.remove(ids.single)!;
  }

  /// The titles on screen.
  List<String?> get onScreen => [for (final n in shown.values) n.title];
}

void main() {
  setUpAll(loadShotFonts);

  group('what the phone is told to show', () {
    const fmt = AmountFormat(showDecimals: false);
    final oct18 = dayOf(2026, 10, 18);

    test('not due yet: "due today" on the day, then "still to pay" each day after', () {
      final plans = planNotifications(
        [_bill(nextDue: dayOf(2026, 10, 25))],
        now: DateTime(2026, 10, 18, 10, 18),
        format: fmt,
      );
      expect(plans, hasLength(reminderDaysAhead));
      expect(
        [for (final p in plans) p.when],
        [for (var d = 25; d < 25 + reminderDaysAhead; d++) DateTime(2026, 10, d, 9)],
      );
      expect((plans[0].first, plans[0].title), (true, 'Electric Bill is due today'));
      expect(plans[0].body, 'Usually 6,765. Tap Paid to add the expense.');
      for (final p in plans.skip(1)) {
        expect((p.first, p.title), (false, 'Electric Bill is still to pay'));
        expect(p.body, 'Due since Oct 25. Usually 6,765.');
      }
    });

    test('nothing is told to show before the due day', () {
      // The phone starts a daily notification at its next time of day, also
      // when it was meant for later: so each day gets its own, none daily.
      final now = DateTime(2026, 10, 18, 10, 18);
      final plans = planNotifications(
        [_bill(nextDue: dayOf(2026, 10, 25))],
        now: now,
        format: fmt,
      );
      expect(plans.where((p) => p.when.isBefore(DateTime(2026, 10, 25, 9))), isEmpty);
    });

    test('due today, before its time: still gets "due today" today', () {
      final plans = planNotifications(
        [_bill(nextDue: oct18)],
        now: DateTime(2026, 10, 18, 7),
        format: fmt,
      );
      expect(
        [for (final p in plans.take(3)) (p.when, p.first)],
        [(DateTime(2026, 10, 18, 9), true), (DateTime(2026, 10, 19, 9), false), (DateTime(2026, 10, 20, 9), false)],
      );
    });

    test('due today, its time passed: reminded again from tomorrow', () {
      final plans = planNotifications(
        [_bill(nextDue: oct18)],
        now: DateTime(2026, 10, 18, 10, 18),
        format: fmt,
      );
      expect(plans, hasLength(reminderDaysAhead));
      expect((plans.first.when, plans.first.first), (DateTime(2026, 10, 19, 9), false));
      expect(plans.first.title, 'Electric Bill is still to pay');
      expect(plans.last.when, DateTime(2026, 10, 18 + reminderDaysAhead, 9));
    });

    test('late: today at its time when that is still ahead', () {
      final plans = planNotifications(
        [_bill(nextDue: oct18 - 3, amount: null, minuteOfDay: 20 * 60 + 30)],
        now: DateTime(2026, 10, 18, 10, 18),
        format: fmt,
      );
      expect((plans.first.when, plans.first.first), (DateTime(2026, 10, 18, 20, 30), false));
      expect(plans.first.body, 'Due since Oct 15. Tap Paid when it is done.');
    });

    test('one notification per reminder and day, never the same id, the same id for the same day', () {
      final bills = [
        _bill(id: 1, nextDue: oct18 + 2),
        _bill(id: 2, nextDue: oct18 + 5),
        _bill(id: 3, nextDue: oct18 - 1),
      ];
      final plans = planNotifications(bills, now: DateTime(2026, 10, 18, 10, 18), format: fmt);
      expect(plans, hasLength(3 * reminderDaysAhead));
      expect({for (final p in plans) p.id}, hasLength(plans.length));
      expect({for (final p in plans) p.reminderId}, {1, 2, 3});
      // A day later the days they share keep their ids.
      final later = planNotifications(bills, now: DateTime(2026, 10, 19, 10, 18), format: fmt);
      final ids = {for (final p in plans) (p.reminderId, p.when): p.id};
      for (final p in later) {
        final before = ids[(p.reminderId, p.when)];
        if (before != null) expect(p.id, before);
      }
    });

    test('with very many reminders the soonest are kept, under what the phone allows', () {
      final bills = [for (var i = 1; i <= 60; i++) _bill(id: i, nextDue: oct18 + i)];
      final plans = planNotifications(bills, now: DateTime(2026, 10, 18, 10, 18), format: fmt);
      expect(plans.length, lessThanOrEqualTo(400));
      expect(plans.first.when, DateTime(2026, 10, 19, 9));
      // Whatever is kept of a reminder starts with its "due today".
      final firstOf = <int, NotificationPlan>{};
      for (final p in plans) {
        firstOf.putIfAbsent(p.reminderId, () => p);
      }
      expect(firstOf.values.every((p) => p.first), isTrue);
    });
  });

  group('what a sync changes on the phone', () {
    const fmt = AmountFormat(showDecimals: false);
    final oct18 = dayOf(2026, 10, 18);

    List<NotificationPlan> plansAt(
      DateTime now, {
      int? nextDue,
      int minuteOfDay = 540,
      String name = 'Electric Bill',
    }) => planNotifications(
      [_bill(nextDue: nextDue ?? oct18, minuteOfDay: minuteOfDay, name: name)],
      now: now,
      format: fmt,
    );

    test('the first sync schedules everything; the next one nothing', () {
      final phone = _Phone();
      final now = DateTime(2026, 10, 18, 8, 55);
      expect(phone.sync(plansAt(now), now).schedule, hasLength(reminderDaysAhead));
      final again = phone.sync(plansAt(now), now);
      expect(again.schedule, isEmpty);
      expect(again.remove, isEmpty);
    });

    test('the app coming back just after the time leaves today\'s notification waiting', () {
      final phone = _Phone();
      final early = DateTime(2026, 10, 18, 8, 55);
      phone.sync(plansAt(early), early);
      final waiting = phone.waiting.keys.toList();
      // 9:00 has passed and the phone has not shown it yet (it may be late).
      final late = DateTime(2026, 10, 18, 9, 0, 26);
      final changes = phone.sync(plansAt(late), late);
      expect(changes.remove, isEmpty);
      expect(phone.waiting.keys, containsAll(waiting));
      // Only the new last day was added.
      expect([for (final p in changes.schedule) p.when], [DateTime(2026, 10, 18 + reminderDaysAhead, 9)]);
      phone.show(DateTime(2026, 10, 18, 9));
      expect(phone.onScreen, ['Electric Bill is due today']);
    });

    test('the same on a later day: "still to pay" is not lost either', () {
      final phone = _Phone();
      final early = DateTime(2026, 10, 18, 8, 55);
      phone.sync(plansAt(early), early);
      phone.show(DateTime(2026, 10, 18, 9));
      final late = DateTime(2026, 10, 19, 9, 20);
      final changes = phone.sync(plansAt(late), late);
      expect(changes.remove, isEmpty);
      phone.show(DateTime(2026, 10, 19, 9));
      expect(phone.onScreen, ['Electric Bill is due today', 'Electric Bill is still to pay']);
    });

    test('while the bill stays due, a sync only adds the days ahead', () {
      final phone = _Phone();
      final early = DateTime(2026, 10, 18, 8, 55);
      phone.sync(plansAt(early), early);
      phone.show(DateTime(2026, 10, 18, 9));
      for (final now in [DateTime(2026, 10, 18, 14), DateTime(2026, 10, 19, 7), DateTime(2026, 10, 21, 23, 59)]) {
        final changes = phone.sync(plansAt(now), now);
        expect(changes.remove, isEmpty, reason: '$now');
        expect(changes.schedule.every((p) => !p.first), isTrue, reason: '$now');
        expect(phone.shown, hasLength(1), reason: '$now');
      }
      // Nothing waits twice for one day.
      expect({for (final w in phone.waiting.values) w.payload}, hasLength(phone.waiting.length));
    });

    test('paid: what is on screen goes, and the next due day is set', () {
      final phone = _Phone();
      final early = DateTime(2026, 10, 18, 8, 55);
      phone.sync(plansAt(early), early);
      phone.show(DateTime(2026, 10, 18, 9));
      phone.show(DateTime(2026, 10, 19, 9));
      final now = DateTime(2026, 10, 19, 14);
      final changes = phone.sync(plansAt(now, nextDue: dayOf(2026, 11, 18)), now);
      expect(phone.shown, isEmpty);
      expect(changes.schedule, hasLength(reminderDaysAhead));
      expect(phone.waiting, hasLength(reminderDaysAhead));
      expect(phone.waiting.values.every((w) => w.body!.contains('Nov 18') || w.title!.endsWith('due today')), isTrue);
    });

    test('deleted: everything of that bill goes, shown or not', () {
      final phone = _Phone();
      final early = DateTime(2026, 10, 18, 8, 55);
      phone.sync(plansAt(early), early);
      phone.sync(const [], early);
      expect(phone.waiting, isEmpty);

      phone.sync(plansAt(early), early);
      phone.show(DateTime(2026, 10, 18, 9));
      final changes = phone.sync(const [], DateTime(2026, 10, 18, 9, 30));
      expect(changes.schedule, isEmpty);
      expect(phone.shown, isEmpty);
      expect(phone.waiting, isEmpty);
    });

    test('a new time, a new name: scheduled again', () {
      final phone = _Phone();
      final early = DateTime(2026, 10, 18, 7);
      phone.sync(plansAt(early), early);
      expect(phone.sync(plansAt(early, minuteOfDay: 600), early).schedule, hasLength(reminderDaysAhead));
      expect(phone.sync(plansAt(early, minuteOfDay: 600, name: 'Power'), early).schedule, hasLength(reminderDaysAhead));
      expect(phone.sync(plansAt(early, minuteOfDay: 600, name: 'Power'), early).schedule, isEmpty);
      expect(phone.waiting, hasLength(reminderDaysAhead));
    });

    test('what version 1.2.0 scheduled is replaced', () {
      final phone = _Phone();
      final now = DateTime(2026, 10, 18, 10);
      // It scheduled "due today" as 2 and a daily "still to pay" as 3, with
      // only the reminder's id as payload. The daily one is on screen.
      phone.waiting[3] = const HeldNotification(id: 3, title: 'Electric Bill is still to pay', body: 'x', payload: '1');
      phone.shown[3] = phone.waiting[3]!;
      phone.sync(plansAt(now), now);
      expect(phone.waiting.keys, isNot(contains(3)));
      expect(phone.waiting, hasLength(reminderDaysAhead));
      // Taking its alarm away takes it off the screen too; the next one comes
      // at the bill's next time.
      expect(phone.shown, isEmpty);
    });

    test('asked to be exact where it was not: scheduled again', () {
      final phone = _Phone();
      final now = DateTime(2026, 10, 18, 7);
      phone.sync(plansAt(now), now, exact: false);
      expect(phone.sync(plansAt(now), now, exact: false).schedule, isEmpty);
      expect(phone.sync(plansAt(now), now).schedule, hasLength(reminderDaysAhead));
    });

    test('a tap finds its reminder in the old and the new payload', () {
      final plan = plansAt(DateTime(2026, 10, 18, 7)).first;
      expect(reminderOfPayload(notificationPayload(plan, exact: true)), 1);
      expect(reminderOfPayload(notificationPayload(plan, exact: false)), 1);
      expect(reminderOfPayload('17'), 17);
      expect(reminderOfPayload(null), isNull);
      expect(reminderOfPayload(''), isNull);
    });
  });

  group('a payment already entered', () {
    Expense spent({int id = 1, required int day, String note = '', int amount = 234000}) => Expense(
      id: id,
      pocketId: 1,
      categoryId: 6,
      amount: amount,
      note: note,
      day: day,
      createdAt: DateTime(2026, 10, 1),
      updatedAt: DateTime(2026, 10, 1),
    );

    test('is looked for from the day after the bill was last due', () {
      final monthly = _bill(nextDue: dayOf(2026, 10, 18));
      expect(paymentsSince(monthly), dayOf(2026, 9, 19));
      final last = _bill(nextDue: dayOf(2026, 3, 31)).copyWith(monthDay: const Value(31));
      expect(paymentsSince(last), dayOf(2026, 3, 1), reason: 'the 31st was February 28');
      final weekly = monthly.copyWith(repeat: ReminderRepeat.weekly.index);
      expect(paymentsSince(weekly), dayOf(2026, 10, 12));
      final daily = monthly.copyWith(repeat: ReminderRepeat.daily.index);
      expect(paymentsSince(daily), dayOf(2026, 10, 18));
    });

    test('a bill named after its category: the latest expense there', () {
      final bill = _bill(nextDue: dayOf(2026, 10, 18));
      final newest = spent(id: 2, day: dayOf(2026, 10, 15), note: 'October');
      final older = spent(day: dayOf(2026, 10, 2));
      expect(paymentAmong([newest, older], bill, 'Electric bill '), newest);
      expect(paymentAmong(const [], bill, 'Electric Bill'), isNull);
    });

    test('a bill with a name of its own: its name in the title, or its usual amount', () {
      final bill = _bill(name: 'Netflix', amount: 50000, nextDue: dayOf(2026, 10, 18));
      final other = spent(id: 3, day: dayOf(2026, 10, 16), note: 'Spotify');
      final named = spent(id: 2, day: dayOf(2026, 10, 15), note: 'netflix october', amount: 55000);
      final same = spent(day: dayOf(2026, 10, 12), amount: 50000);
      expect(paymentAmong([other, named, same], bill, 'Online Subscriptions'), named);
      expect(paymentAmong([other, same], bill, 'Online Subscriptions'), same);
      expect(paymentAmong([other], bill, 'Online Subscriptions'), isNull);
    });
  });

  group('the Reminders tab', () {
    testWidgets('lists what is due and what comes up; the bell wears a dot', (tester) async {
      final db = await sampleDatabase(tester);
      await tester.runAsync(() => fillSampleReminders(db));
      await pumpApp(tester, db: db);
      expect(tester.widget<AppNavBar>(find.byType(AppNavBar)).billsDue, isTrue);
      await tapTab(tester, 'Reminders');
      expect(find.byType(RemindersScreen), findsOneWidget);
      expect(find.text('2 to pay'), findsOneWidget);
      // The one waiting longest is first.
      final due = tester.widgetList<DueReminderRow>(find.byType(DueReminderRow)).map((r) => r.reminder.name);
      expect(due, ['Internet Bill', 'Electric Bill']);
      expect(find.textContaining('3 days late'), findsOneWidget);
      expect(find.textContaining('Due today'), findsOneWidget);
      for (final (name, next) in [
        ('Groceries', 'Fri'),
        ('Phone', 'Oct 25'),
        ('House Rent', 'Nov 1'),
        ('Gym', 'Nov 5'),
      ]) {
        expect(find.widgetWithText(ListRow, name), findsOneWidget);
        expect(find.descendant(of: find.widgetWithText(ListRow, name), matching: find.text(next)), findsOneWidget);
      }
      expect(find.text('Every Friday'), findsOneWidget);
      // The line wraps with large text, so its last words are kept together.
      expect(noteText('Every month on the 1st'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('with no reminders it says so, and the bell has no dot', (tester) async {
      final db = await sampleDatabase(tester);
      await pumpApp(tester, db: db, location: Routes.reminders);
      expect(find.text('No reminders yet'), findsOneWidget);
      expect(find.text('Due now'), findsNothing);
      expect(find.text('Coming up'), findsNothing);
      expect(tester.widget<AppNavBar>(find.byType(AppNavBar)).billsDue, isFalse);
      await closeApp(tester, db);
    });
  });

  group('paying and skipping', () {
    testWidgets('Paid, Add the expense: filled in; Save adds it and moves the bill on', (tester) async {
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      final phone = FakeReminderNotifications();
      await pumpApp(tester, db: db, location: Routes.reminders, notifications: phone);
      await tester.tap(find.bySemanticsLabel(RegExp('Mark Internet Bill as paid')));
      await settleFor(tester);
      expect(find.byType(AddScreen), findsNothing, reason: 'it asks first');
      await tester.tap(find.text('Add the expense'));
      await settle(tester);
      final add = tester.widget<AddScreen>(find.byType(AddScreen));
      expect(add.reminderId, ids['Internet Bill']);
      expect(find.text('1,200'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await settleFor(tester);
      expect(find.byType(AddScreen), findsNothing);
      expect(find.text('Internet Bill paid'), findsOneWidget);
      expect(find.text('Next reminder: Nov 15'), findsOneWidget);
      expect(find.text('1 to pay'), findsOneWidget);

      final today = await tester.runAsync(() => ExpensesRepo(db).listRange(1, sampleToday, sampleToday));
      final added = today!.where((e) => e.amount == 120000).single;
      expect(added.note, '');
      final r = await tester.runAsync(() => RemindersRepo(db).get(ids['Internet Bill']!));
      expect(r!.nextDue, dayOf(2026, 11, 15));
      // The phone no longer nags about it: it is told about November.
      final next = phone.scheduled.firstWhere((p) => p.title == 'Internet Bill is due today');
      expect(next.when, DateTime(2026, 11, 15, 9));
      final again = phone.scheduled.firstWhere((p) => p.title == 'Internet Bill is still to pay');
      expect(again.when, DateTime(2026, 11, 16, 9));
      hideToast();
      await closeApp(tester, db);
    });

    testWidgets('Cancel there leaves at once and the bill stays due', (tester) async {
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      await pumpApp(tester, db: db, location: Routes.reminders);
      await tester.tap(find.bySemanticsLabel(RegExp('Mark Electric Bill as paid')));
      await settleFor(tester);
      await tester.tap(find.text('Add the expense'));
      await settle(tester);
      expect(find.text('6,765'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      // Nothing was typed: no "Discard?" question.
      expect(find.byType(AddScreen), findsNothing);
      expect(find.byType(RemindersScreen), findsOneWidget);
      final r = await tester.runAsync(() => RemindersRepo(db).get(ids['Electric Bill']!));
      expect(r!.nextDue, sampleToday);
      await closeApp(tester, db);
    });

    testWidgets('Paid, Already added: the bill moves on, nothing is added, with Undo', (tester) async {
      // Reported on 2026-12-24: the bill was already entered, and Paid only
      // led to entering it again.
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      final phone = FakeReminderNotifications();
      await pumpApp(tester, db: db, notifications: phone);
      final electric = (await tester.runAsync(() => RemindersRepo(db).get(ids['Electric Bill']!)))!;
      await tester.runAsync(
        () => ExpensesRepo(db).add(
          pocketId: electric.pocketId,
          categoryId: electric.categoryId,
          amount: 234000,
          day: sampleToday - 1,
        ),
      );
      final count = await tester.runAsync(() => ExpensesRepo(db).count(1));
      await tester.tap(find.bySemanticsLabel(RegExp('Mark Electric Bill as paid')));
      await settleFor(tester);
      expect(noteText('Is the payment already in your expenses?'), findsOneWidget);
      expect(find.text('2,340 on Oct 17'), findsOneWidget);

      await tester.tap(find.text('Already added'));
      await settleFor(tester);
      expect(find.byType(AddScreen), findsNothing);
      expect(find.text('Electric Bill paid'), findsOneWidget);
      expect(find.text('Next reminder: Nov 18'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Mark Electric Bill as paid')), findsNothing);
      expect(await tester.runAsync(() => ExpensesRepo(db).count(1)), count, reason: 'nothing is added');
      var r = await tester.runAsync(() => RemindersRepo(db).get(ids['Electric Bill']!));
      expect(r!.nextDue, dayOf(2026, 11, 18));
      final next = phone.scheduled.firstWhere((p) => p.title == 'Electric Bill is due today');
      expect(next.when, DateTime(2026, 11, 18, 9));

      await tester.tap(find.text('Undo'));
      await settleFor(tester);
      r = await tester.runAsync(() => RemindersRepo(db).get(ids['Electric Bill']!));
      expect(r!.nextDue, sampleToday);
      expect(find.bySemanticsLabel(RegExp('Mark Electric Bill as paid')), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('Paid with no payment found still offers Already added; closing it changes nothing', (tester) async {
      final db = openTestDatabase();
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      await pumpApp(tester, db: db, location: Routes.reminders);
      await tester.tap(find.bySemanticsLabel(RegExp('Mark Electric Bill as paid')));
      await settleFor(tester);
      expect(find.text('Already added'), findsOneWidget);
      expect(find.textContaining(' on Oct'), findsNothing);
      await tester.tapAt(const Offset(180, 60));
      await settle(tester);
      expect(find.text('Already added'), findsNothing);
      final r = await tester.runAsync(() => RemindersRepo(db).get(ids['Electric Bill']!));
      expect(r!.nextDue, sampleToday);
      await closeApp(tester, db);
    });

    testWidgets('the sheet of the row can mark it paid without an expense too', (tester) async {
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      await pumpApp(tester, db: db, location: Routes.reminders);
      final count = await tester.runAsync(() => ExpensesRepo(db).count(1));
      await tester.tap(find.text('Electric Bill'));
      await settleFor(tester);
      await tester.tap(find.text('Paid, already added'));
      await settleFor(tester);
      expect(find.text('Electric Bill paid'), findsOneWidget);
      expect(await tester.runAsync(() => ExpensesRepo(db).count(1)), count);
      final r = await tester.runAsync(() => RemindersRepo(db).get(ids['Electric Bill']!));
      expect(r!.nextDue, dayOf(2026, 11, 18));
      hideToast();
      await closeApp(tester, db);
    });

    testWidgets('a tap on the row offers Skip this time, with Undo', (tester) async {
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      await pumpApp(tester, db: db, location: Routes.reminders);
      final count = await tester.runAsync(() => ExpensesRepo(db).count(1));
      await tester.tap(find.text('Electric Bill'));
      await settleFor(tester);
      expect(find.text('Paid, add the expense'), findsOneWidget);
      expect(find.text('Edit reminder'), findsOneWidget);
      expect(find.text('Due today. Usually 6,765.'), findsOneWidget);
      await tester.tap(find.text('Skip this time'));
      await settleFor(tester);
      expect(find.text('Electric Bill skipped'), findsOneWidget);
      expect(find.text('Next reminder: Nov 18'), findsOneWidget);
      var r = await tester.runAsync(() => RemindersRepo(db).get(ids['Electric Bill']!));
      expect(r!.nextDue, dayOf(2026, 11, 18));
      expect(await tester.runAsync(() => ExpensesRepo(db).count(1)), count, reason: 'a skip adds nothing');

      await tester.tap(find.text('Undo'));
      await settleFor(tester);
      r = await tester.runAsync(() => RemindersRepo(db).get(ids['Electric Bill']!));
      expect(r!.nextDue, sampleToday);
      expect(find.text('2 to pay'), findsOneWidget);
      await closeApp(tester, db);
    });
  });

  testWidgets('skipping the last bill due still says so, with Undo', (tester) async {
    // The row goes (nothing is due any more) while the skip is still
    // finishing: the toast must not go with it (review of 2026-12-03).
    final db = await sampleDatabase(tester);
    final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
    final repo = _SlowReminders(db);
    await pumpApp(
      tester,
      db: db,
      location: Routes.reminders,
      overrides: [remindersRepoProvider.overrideWithValue(repo)],
    );
    await tester.runAsync(() => RemindersRepo(db).markDone(ids['Internet Bill']!));
    await settleFor(tester);
    expect(find.text('1 to pay'), findsOneWidget);

    await tester.tap(find.text('Electric Bill'));
    await settleFor(tester);
    repo.gate = Completer<void>();
    await tester.tap(find.text('Skip this time'));
    for (var i = 0; i < 20 && find.text('Due now').evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Due now'), findsNothing, reason: 'the row has gone');
    repo.gate!.complete();
    await settleFor(tester);
    expect(find.text('Electric Bill skipped'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await settleFor(tester);
    expect(find.text('1 to pay'), findsOneWidget);
    await closeApp(tester, db);
  });

  group('Home', () {
    testWidgets('shows Bills to pay on this month of the bill\'s pocket only', (tester) async {
      final db = await sampleDatabase(tester);
      await tester.runAsync(() async {
        await fillSampleReminders(db);
        await PocketsRepo(db).add(name: 'Business', emoji: '\u{1F4BC}');
      });
      final business = await tester.runAsync(
        () async => (await PocketsRepo(db).all()).firstWhere((p) => p.name == 'Business').id,
      );
      await pumpApp(tester, db: db);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Bills to pay'), findsOneWidget);
      expect(find.text('2 due'), findsOneWidget);
      // Last month: nothing to do there.
      final container = appContainer(tester);
      container.read(homeMonthProvider.notifier).show((year: 2026, month: 9));
      await settle(tester);
      expect(find.text('Spent in September'), findsOneWidget);
      expect(find.text('Bills to pay'), findsNothing);
      container.read(homeMonthProvider.notifier).show((year: 2026, month: 10));
      await settle(tester);
      expect(find.text('Bills to pay'), findsOneWidget);
      // Another pocket: these bills are not paid from it.
      await tester.runAsync(() => container.read(settingsProvider.notifier).setCurrentPocketId(business!));
      await settleFor(tester);
      expect(find.text('Business'), findsOneWidget);
      expect(find.text('Bills to pay'), findsNothing);
      // The bell still says a bill is waiting.
      expect(tester.widget<AppNavBar>(find.byType(AppNavBar)).billsDue, isTrue);
      await closeApp(tester, db);
    });

    testWidgets('no card when nothing is due', (tester) async {
      // Home without reminders: where the first day card sits.
      final bare = await sampleDatabase(tester);
      await pumpApp(tester, db: bare);
      final plain = tester.getRect(find.text('Today')).top;
      await closeApp(tester, bare);

      final db = await sampleDatabase(tester);
      await tester.runAsync(() => fillSampleReminders(db, due: false));
      await pumpApp(tester, db: db);
      expect(find.text('Bills to pay'), findsNothing);
      expect(tester.getRect(find.text('Today')).top, plain, reason: 'the empty card takes no room');
      await closeApp(tester, db);
    });
  });

  group('Add and Edit reminder', () {
    testWidgets('a new reminder: category names it, Save asks the phone once', (tester) async {
      final db = openTestDatabase();
      final phone = FakeReminderNotifications();
      await pumpApp(tester, db: db, location: Routes.reminders, notifications: phone);
      await tester.tap(find.text('Add reminder'));
      await settle(tester);
      expect(find.byType(ReminderFormScreen), findsOneWidget);
      Pill save() => tester.widget<Pill>(find.widgetWithText(Pill, 'Save'));
      expect(save().onTap, isNull, reason: 'no category yet');

      await tester.tap(find.text('Choose a category'));
      await settle(tester);
      await tester.tap(find.text('Gas'));
      await settle(tester);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, 'Gas');
      expect(save().onTap, isNotNull);
      // A new monthly reminder starts on today's day of the month.
      expect(find.text('18th'), findsOneWidget);
      expect(find.text('9:00 AM'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, '12x');
      await settle(tester);
      await tester.enterText(find.byType(TextField).last, '1250.50');
      await settle(tester);
      await tester.tap(find.text('Save'));
      await settleFor(tester);
      expect(find.byType(ReminderFormScreen), findsNothing);

      final r = (await tester.runAsync(() => RemindersRepo(db).all()))!.single;
      expect((r.name, r.amount, r.repeat, r.monthDay, r.weekday, r.minuteOfDay), ('Gas', 125050, 2, 18, null, 540));
      expect(r.nextDue, sampleToday, reason: 'the 18th is today');
      expect(phone.asked, 1);
      expect(phone.titles.toSet(), {'Gas is still to pay'});
      expect(find.text('Due now'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('after a name is typed, the pickers do not bring the keyboard back', (tester) async {
      final db = openTestDatabase();
      await pumpApp(tester, db: db, location: Routes.newReminder, notifications: FakeReminderNotifications());
      await boardHeight(tester, 1000);

      /// Whether the soft keyboard would be open: a text field has focus.
      bool aFieldHasFocus() =>
          tester.widgetList<EditableText>(find.byType(EditableText)).any((field) => field.focusNode.hasFocus);

      Future<void> typeInName() async {
        await tester.tap(find.byType(TextField).first);
        await settle(tester);
        expect(aFieldHasFocus(), isTrue);
      }

      await typeInName();
      await tester.tap(find.text('Choose a category'));
      await settle(tester);
      await tester.tap(find.text('Gas'));
      await settle(tester);
      expect(aFieldHasFocus(), isFalse, reason: 'after the category sheet');

      await typeInName();
      await tester.tap(find.text('Time'));
      await settle(tester);
      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(aFieldHasFocus(), isFalse, reason: 'after the time sheet');

      await typeInName();
      await tester.tap(find.text('Day of the month'));
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(aFieldHasFocus(), isFalse, reason: 'after the day sheet');

      await tester.tap(find.text('Weekly'));
      await settle(tester);
      await typeInName();
      await tester.tap(find.text('Day of the week'));
      await settle(tester);
      await tester.tap(find.text('Monday'));
      await settle(tester);
      expect(aFieldHasFocus(), isFalse, reason: 'after the weekday sheet');
      await closeApp(tester, db);
    });

    testWidgets('notifications off on the phone: saved all the same, and it says so', (tester) async {
      final db = openTestDatabase();
      final phone = FakeReminderNotifications(allowed: false);
      await pumpApp(tester, db: db, location: Routes.newReminder, notifications: phone);
      await tester.tap(find.text('Choose a category'));
      await settle(tester);
      await tester.tap(find.text('Gym'));
      await settle(tester);
      await tester.tap(find.text('Save'));
      await settleFor(tester);
      expect(find.text('Notifications are off for this app'), findsOneWidget);
      expect((await tester.runAsync(() => RemindersRepo(db).all()))!.single.name, 'Gym');
      hideToast();
      await closeApp(tester, db);
    });

    testWidgets('editing: weekly on another day; then Delete reminder', (tester) async {
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      final phone = FakeReminderNotifications();
      await pumpApp(tester, db: db, location: Routes.reminders, notifications: phone);
      await boardHeight(tester, 1000);
      await tester.tap(find.text('Phone'));
      await settle(tester);
      expect(find.text('Edit reminder'), findsOneWidget);
      expect(find.text('25th'), findsOneWidget);
      await tester.tap(find.text('Weekly'));
      await settle(tester);
      expect(find.text('Day of the month'), findsNothing);
      await tester.tap(find.text('Day of the week'));
      await settle(tester);
      await tester.tap(find.text('Wednesday'));
      await settle(tester);
      await tester.tap(find.text('Save'));
      await settleFor(tester);
      var r = await tester.runAsync(() => RemindersRepo(db).get(ids['Phone']!));
      expect((r!.repeat, r.weekday, r.monthDay), (1, 3, null));
      expect(r.nextDue, dayOf(2026, 10, 21));
      expect(phone.asked, 0, reason: 'only a new reminder asks');
      expect(find.text('Every Wednesday'), findsOneWidget);

      await tester.tap(find.text('Phone'));
      await settle(tester);
      await tester.tap(find.text('Delete reminder'));
      await settle(tester);
      expect(find.text('Delete this reminder?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await settleFor(tester);
      r = await tester.runAsync(() => RemindersRepo(db).get(ids['Phone']!));
      expect(r, isNull);
      expect(find.byType(RemindersScreen), findsOneWidget);
      expect(phone.titles.where((t) => t.startsWith('Phone')), isEmpty);
      await closeApp(tester, db);
    });
  });

  group('a tap on a notification', () {
    testWidgets('Paid asks on Reminders, then opens Add expense; Skip skips it', (tester) async {
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      final phone = FakeReminderNotifications();
      await pumpApp(tester, db: db, notifications: phone);
      expect(phone.scheduled, isNotEmpty, reason: 'scheduled when the app starts');

      phone.tap(ids['Electric Bill']!, ReminderTapAction.paid);
      await settleFor(tester);
      expect(find.byType(RemindersScreen), findsOneWidget);
      await tester.tap(find.text('Add the expense'));
      await settleFor(tester);
      expect(tester.widget<AddScreen>(find.byType(AddScreen)).reminderId, ids['Electric Bill']);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(find.byType(RemindersScreen), findsOneWidget);

      phone.tap(ids['Internet Bill']!, ReminderTapAction.skip);
      await settleFor(tester);
      final r = await tester.runAsync(() => RemindersRepo(db).get(ids['Internet Bill']!));
      expect(r!.nextDue, dayOf(2026, 11, 15));
      await closeApp(tester, db);
    });

    testWidgets('Paid, Already added: marked paid with a toast, also when the tap opened the app', (tester) async {
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      final phone = FakeReminderNotifications(launch: ReminderTap(ids['Electric Bill']!, ReminderTapAction.paid));
      await pumpApp(tester, db: db, notifications: phone);
      await settleFor(tester);
      expect(find.byType(RemindersScreen), findsOneWidget);
      await tester.tap(find.text('Already added'));
      await settleFor(tester);
      expect(find.text('Electric Bill paid'), findsOneWidget);
      expect(find.byType(AddScreen), findsNothing);
      final r = await tester.runAsync(() => RemindersRepo(db).get(ids['Electric Bill']!));
      expect(r!.nextDue, dayOf(2026, 11, 18));
      hideToast();
      await closeApp(tester, db);
    });

    testWidgets('an expense being added is not lost without asking', (tester) async {
      // Review of 2026-12-03: the tap went to Reminders at once, and what
      // was typed on Add expense was gone.
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      final phone = FakeReminderNotifications();
      await pumpApp(tester, db: db, notifications: phone);
      await tester.tap(find.bySemanticsLabel('Add expense'));
      await settle(tester);
      await tester.tap(find.text('Snacks'));
      await settle(tester);
      for (final k in ['4', '5']) {
        await tester.tap(find.text(k).last);
        await tester.pump();
      }
      await settle(tester);

      phone.tap(ids['Electric Bill']!, ReminderTapAction.open);
      await settleFor(tester);
      expect(find.text('Discard this expense?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await settleFor(tester);
      expect(find.byType(AddScreen), findsOneWidget);
      expect(find.byType(RemindersScreen), findsNothing);
      expect(find.text('45'), findsWidgets, reason: 'what was typed is still there');

      // Skip from the notification still skips, whatever the answer.
      phone.tap(ids['Internet Bill']!, ReminderTapAction.skip);
      await settleFor(tester);
      final r = await tester.runAsync(() => RemindersRepo(db).get(ids['Internet Bill']!));
      expect(r!.nextDue, dayOf(2026, 11, 15));
      await tester.tap(find.text('Discard'));
      await settleFor(tester);
      expect(find.byType(AddScreen), findsNothing);
      expect(find.byType(RemindersScreen), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('the one that opened the app lands on Reminders', (tester) async {
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      final phone = FakeReminderNotifications(launch: ReminderTap(ids['Electric Bill']!, ReminderTapAction.open));
      await pumpApp(tester, db: db, notifications: phone);
      await settleFor(tester);
      expect(find.byType(RemindersScreen), findsOneWidget);
      expect(find.byType(AddScreen), findsNothing);
      await closeApp(tester, db);
    });
  });
}
