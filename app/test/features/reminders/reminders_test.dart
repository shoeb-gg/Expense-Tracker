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

void main() {
  setUpAll(loadShotFonts);

  group('what the phone is told to show', () {
    const fmt = AmountFormat(showDecimals: false);
    final oct18 = dayOf(2026, 10, 18);

    test('not due yet: "due today" on the day, then every day after', () {
      final plans = planNotifications(
        [_bill(nextDue: dayOf(2026, 10, 25))],
        now: DateTime(2026, 10, 18, 10, 18),
        format: fmt,
      );
      expect(plans, hasLength(2));
      expect((plans[0].id, plans[0].when, plans[0].daily), (2, DateTime(2026, 10, 25, 9), false));
      expect(plans[0].title, 'Electric Bill is due today');
      expect(plans[0].body, 'Usually 6,765. Tap Paid to add the expense.');
      expect((plans[1].id, plans[1].when, plans[1].daily), (3, DateTime(2026, 10, 26, 9), true));
      expect(plans[1].title, 'Electric Bill is still to pay');
      expect(plans[1].body, 'Due since Oct 25. Usually 6,765.');
    });

    test('due today, before its time: still gets "due today" today', () {
      final plans = planNotifications(
        [_bill(nextDue: oct18)],
        now: DateTime(2026, 10, 18, 7),
        format: fmt,
      );
      expect(plans.map((p) => (p.when, p.daily)), [
        (DateTime(2026, 10, 18, 9), false),
        (DateTime(2026, 10, 19, 9), true),
      ]);
    });

    test('due today, its time passed: reminded again from tomorrow', () {
      final plans = planNotifications(
        [_bill(nextDue: oct18)],
        now: DateTime(2026, 10, 18, 10, 18),
        format: fmt,
      );
      expect(plans, hasLength(1));
      expect((plans.single.id, plans.single.when, plans.single.daily), (3, DateTime(2026, 10, 19, 9), true));
    });

    test('late: today at its time when that is still ahead', () {
      final plans = planNotifications(
        [_bill(nextDue: oct18 - 3, amount: null, minuteOfDay: 20 * 60 + 30)],
        now: DateTime(2026, 10, 18, 10, 18),
        format: fmt,
      );
      expect((plans.single.when, plans.single.daily), (DateTime(2026, 10, 18, 20, 30), true));
      expect(plans.single.body, 'Due since Oct 15. Tap Paid when it is done.');
    });

    test('two notifications per reminder, never the same id', () {
      final plans = planNotifications(
        [_bill(id: 1, nextDue: oct18 + 2), _bill(id: 2, nextDue: oct18 + 5), _bill(id: 3, nextDue: oct18 - 1)],
        now: DateTime(2026, 10, 18, 10, 18),
        format: fmt,
      );
      expect(plans.map((p) => p.id).toList(), [2, 3, 4, 5, 7]);
      expect(plans.map((p) => p.reminderId).toSet(), {1, 2, 3});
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
    testWidgets('Paid opens Add expense filled in; Save adds it and moves the bill on', (tester) async {
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      final phone = FakeReminderNotifications();
      await pumpApp(tester, db: db, location: Routes.reminders, notifications: phone);
      await tester.tap(find.bySemanticsLabel(RegExp('Mark Internet Bill as paid')));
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

    testWidgets('a tap on the row offers Skip this time, with Undo', (tester) async {
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      await pumpApp(tester, db: db, location: Routes.reminders);
      final count = await tester.runAsync(() => ExpensesRepo(db).count(1));
      await tester.tap(find.text('Electric Bill'));
      await settle(tester);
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
      expect(phone.titles, ['Gas is still to pay']);
      expect(find.text('Due now'), findsOneWidget);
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
    testWidgets('Paid opens Add expense for that bill; Skip skips it', (tester) async {
      final db = await sampleDatabase(tester);
      final ids = (await tester.runAsync(() => fillSampleReminders(db)))!;
      final phone = FakeReminderNotifications();
      await pumpApp(tester, db: db, notifications: phone);
      expect(phone.scheduled, isNotEmpty, reason: 'scheduled when the app starts');

      phone.tap(ids['Electric Bill']!, ReminderTapAction.paid);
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
