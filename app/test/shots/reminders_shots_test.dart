/// Pictures of the real bill reminders screens, to hold against the design.
@Tags(['shots'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/widgets/kit.dart';

import '../support/board.dart';
import '../support/nav.dart';
import '../support/reminder_samples.dart';
import '../support/shots.dart';

void main() {
  setUpAll(loadShotFonts);

  testWidgets('the Reminders tab, the due sheet and the Insights menu', (tester) async {
    final db = await sampleDatabase(tester);
    await tester.runAsync(() => fillSampleReminders(db));
    await pumpApp(tester, db: db, location: Routes.reminders);
    await takeShot(tester, 'reminders_tab');

    await tester.tap(find.text('Electric Bill'));
    await settleFor(tester);
    await takeShot(tester, 'reminders_due_sheet');
    await tester.tapAt(const Offset(180, 60));
    await settle(tester);

    await tapTab(tester, 'Insights');
    await takeShot(tester, 'insights_menu');
    await closeApp(tester, db);
  });

  testWidgets('the Reminders tab with none', (tester) async {
    final db = await sampleDatabase(tester);
    await pumpApp(tester, db: db, location: Routes.reminders);
    await takeShot(tester, 'reminders_empty');
    await closeApp(tester, db);
  });

  testWidgets('Home with bills to pay, then paying one', (tester) async {
    final db = await sampleDatabase(tester);
    await tester.runAsync(() => fillSampleReminders(db));
    await pumpApp(tester, db: db);
    await takeShot(tester, 'reminders_home');

    await tester.tap(find.widgetWithText(Pill, 'Paid').first);
    await settleFor(tester);
    await takeShot(tester, 'reminders_paid_sheet');
    await tester.tap(find.text('Add the expense'));
    await settle(tester);
    await takeShot(tester, 'reminders_pay');
    await tester.tap(find.text('Save'));
    await settleFor(tester);
    await takeShot(tester, 'reminders_paid');
    hideToast();
    await closeApp(tester, db);
  });

  testWidgets('a bill already entered: the sheet shows it, then the toast', (tester) async {
    final db = await sampleDatabase(tester);
    await tester.runAsync(() => fillSampleReminders(db));
    await pumpApp(tester, db: db);
    await tester.tap(find.bySemanticsLabel(RegExp('Mark Electric Bill as paid')));
    await settleFor(tester);
    await takeShot(tester, 'reminders_already_sheet');
    await tester.tap(find.text('Already added'));
    await settleFor(tester);
    await takeShot(tester, 'reminders_already_done');
    hideToast();
    await closeApp(tester, db);
  });

  testWidgets('Add reminder and Edit reminder', (tester) async {
    final db = await sampleDatabase(tester);
    await tester.runAsync(() => fillSampleReminders(db));
    await pumpApp(tester, db: db, location: Routes.reminders);
    await tester.tap(find.text('Add reminder'));
    await settle(tester);
    await takeShot(tester, 'reminder_form_new');
    await tester.tap(find.text('Choose a category'));
    await settle(tester);
    await takeShot(tester, 'reminder_form_category');
    await tester.tap(find.text('Gas'));
    await settle(tester);
    await tester.tap(find.text('Day of the month'));
    await settle(tester);
    await takeShot(tester, 'reminder_form_month_day');
    await tester.tapAt(const Offset(180, 60));
    await settle(tester);
    await tester.tap(find.text('Time'));
    await settle(tester);
    await takeShot(tester, 'reminder_form_time');
    await tester.tapAt(const Offset(180, 60));
    await settle(tester);
    await tester.tap(find.text('Weekly'));
    await settle(tester);
    await takeShot(tester, 'reminder_form_weekly');
    await tester.tap(find.text('Cancel'));
    await settle(tester);

    await boardHeight(tester, 900);
    await tester.tap(find.text('House Rent'));
    await settle(tester);
    await takeShot(tester, 'reminder_form_edit');
    await closeApp(tester, db);
  });
}
