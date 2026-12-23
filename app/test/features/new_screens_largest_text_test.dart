import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/data/budgets_repo.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/features/home/pocket_button.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/state/settings.dart';

import '../support/board.dart' show settleFor;
import '../support/occasion_samples.dart';
import '../support/reminder_samples.dart';
import '../support/shots.dart';
import '../support/text_cut.dart' show lastLineWords, noteText;
import '../support/text_fit.dart';

/// Reminders, Occasions, All expenses, the emoji picker and the budget page
/// at the largest text size on a 360 x 780 phone: nothing overflows and no
/// text is cut. A long name the user typed may end in "…" (as pocket names
/// and expense titles do everywhere); the app's own words and every figure
/// show whole.
void main() {
  setUpAll(loadShotFonts);

  // The ids fillSampleOccasions gives (Personal is 1).
  const sajek = 2;
  const cox = 5;

  Future<AppDatabase> open(WidgetTester tester, String location) async {
    final db = await sampleDatabase(tester);
    await tester.runAsync(() => fillSampleReminders(db));
    await tester.runAsync(() => fillSampleOccasions(db));
    await tester.runAsync(() => BudgetsRepo(db).set(1, 2, 600000));
    await pumpApp(
      tester,
      db: db,
      location: location,
      settings: AppSettings(textScale: textScaleSteps.last),
    );
    return db;
  }

  // The long names of the sample occasions, as the user would type them.
  const typedNames = ["Niece's wedding", "Colleague's birthday"];

  /// The cut texts that are not just a typed name.
  List<String> cut(WidgetTester tester) => [
    for (final t in cutTexts(tester))
      if (!typedNames.any((n) => t.startsWith('"$n"'))) t,
  ];

  /// Looks at the screen as it is, then all the way down its first list.
  Future<void> check(WidgetTester tester, String what) async {
    expect(tester.takeException(), isNull, reason: what);
    expect(cut(tester), isEmpty, reason: what);
    final lists = find.byType(Scrollable);
    if (lists.evaluate().isEmpty) return;
    for (var i = 0; i < 6; i++) {
      await tester.drag(lists.first, const Offset(0, -500), warnIfMissed: false);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: '$what, scrolled');
      expect(cut(tester), isEmpty, reason: '$what, scrolled');
    }
  }

  final screens = <String, String>{
    'Home with bills to pay and occasions': Routes.home,
    'Reminders': Routes.reminders,
    'Add reminder': Routes.newReminder,
    'All occasions': Routes.occasions,
    "a group's page": Routes.occasionGroup(2),
    'an open occasion': Routes.occasion(cox),
    'a finished occasion': Routes.occasion(sajek),
    'New occasion': Routes.newOccasion,
    'Edit occasion': Routes.editOccasion(cox),
    'All expenses': Routes.allExpenses,
    'New category (the emoji card)': Routes.newCategory,
    'New pocket (the emoji card)': Routes.newPocket,
    'All emojis': Routes.emojis,
    // Snacks has a budget (set in open()); Health has none.
    'a budget page': Routes.budget(2),
    'a budget page, an earlier month': Routes.budget(2, day: dayOf(2026, 9, 1)),
    'a budget page with no budget': Routes.budget(10),
  };

  for (final MapEntry(key: what, value: location) in screens.entries) {
    testWidgets('$what fits at the largest text', (tester) async {
      final db = await open(tester, location);
      await check(tester, what);
      await closeApp(tester, db);
    });
  }

  testWidgets('the two sheets of a bill that is due fit at the largest text', (tester) async {
    final db = await open(tester, Routes.reminders);
    await tester.tap(find.bySemanticsLabel(RegExp('Mark Electric Bill as paid')));
    await settleFor(tester);
    expect(find.text('2,470 on Oct 12'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(cut(tester), isEmpty);
    expect(
      lastLineWords(tester, noteText('Is the payment already in your expenses?')).length,
      greaterThanOrEqualTo(2),
    );
    await tester.tapAt(const Offset(180, 60));
    await settle(tester);
    await tester.tap(find.text('Electric Bill'));
    await settleFor(tester);
    expect(find.text('Paid, already added'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(cut(tester), isEmpty);
    await closeApp(tester, db);
  });

  testWidgets('the pocket panel with occasions fits at the largest text', (tester) async {
    final db = await open(tester, Routes.home);
    await tester.tap(find.byType(PocketButton));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(cut(tester), isEmpty);
    await closeApp(tester, db);
  });
}
