import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/core/text_wrap.dart';
import 'package:spill_the_bills/data/budgets_repo.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/features/add/add_screen.dart';
import 'package:spill_the_bills/features/add/category_grid.dart';
import 'package:spill_the_bills/features/budgets/budget_screen.dart';
import 'package:spill_the_bills/features/categories/category_form_screen.dart';
import 'package:spill_the_bills/features/charts/category_screen.dart';
import 'package:spill_the_bills/features/expense/details_screen.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/widgets/budget_ring.dart';
import 'package:spill_the_bills/widgets/kit.dart';

import '../../support/add_support.dart';
import '../../support/board.dart';
import '../../support/shots.dart';

/// A category's budget page: the month against the budget, the six months
/// before it, the month's expenses; and the ways in from Add and Edit
/// expense (holding a ringed tile). Home's ways in are in
/// home_budget_rings_test.dart.
///
/// Snacks in the sample data (Personal), by month of 2026: May 4,175,
/// June 6,505, July 5,600, August 6,580, September 7,175, October 2,770
/// (to the 18th, today).
const int _groceries = 1;
const int _snacks = 2;

void main() {
  setUpAll(loadShotFonts);

  Future<void> budget(WidgetTester tester, AppDatabase db, int pocket, int category, int whole) =>
      tester.runAsync(() => BudgetsRepo(db).set(pocket, category, whole * 100));

  /// The sample data with Snacks on a budget of 6,000, on [location], tall
  /// enough to show the whole page.
  Future<AppDatabase> open(WidgetTester tester, String location, {bool withBudget = true}) async {
    final db = await sampleDatabase(tester);
    if (withBudget) await budget(tester, db, 1, _snacks, 6000);
    await pumpApp(tester, db: db, location: location);
    await boardHeight(tester, 2400);
    return db;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Finder nowPill() => find.bySemanticsLabel('Back to this month');
  Finder figure(String text) => find.text(text, findRichText: true);

  /// The quiet note under the figure (its last words kept together).
  Finder note(String text) => find.text(keepLastWordsTogether(text));

  /// Personal's Snacks of [year]-[month], newest first.
  Future<List<Expense>> snacksOf(WidgetTester tester, AppDatabase db, int year, int month) async {
    final rows = (await tester.runAsync(() => db.select(db.expenses).get()))!;
    return rows
        .where((e) => e.pocketId == 1 && e.categoryId == _snacks && yearMonthOfDay(e.day) == (year: year, month: month))
        .toList()
      ..sort((a, b) => b.day.compareTo(a.day));
  }

  testWidgets('this month: the month card, the ring card, six months and the expenses', (tester) async {
    final db = await open(tester, Routes.budget(_snacks));
    expect(find.text('Monthly budget'), findsOneWidget, reason: 'one pocket: no pocket to name');
    expect(find.text('October 2026'), findsOneWidget);
    // On the month card, and over October's column.
    expect(find.text('2,770'), findsNWidgets(2));
    expect(find.text('of 6,000 · 46% used'), findsOneWidget);
    expect(nowPill(), findsNothing);

    // The ring card: "This month", the ring at 46%, what is left a day.
    expect(find.text('This month'), findsOneWidget);
    expect(find.text('Edit budget'), findsOneWidget);
    expect(find.text('On track'), findsOneWidget);
    expect(figure('3,230 left'), findsOneWidget);
    expect(note('14 days to go · about 230 a day'), findsOneWidget);
    final ring = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.foregroundPainter)
        .whereType<BudgetRingPainter>()
        .single;
    expect(ring.progress, closeTo(2770 / 6000, 0.0001));
    expect(ring.stroke, 5);

    // The six months against the budget, each spoken with its state.
    expect(find.text('Last 6 months'), findsOneWidget);
    expect(find.text('Dashed line = budget 6,000'), findsOneWidget);
    for (final spoken in [
      'May 2026, 4,175, within budget',
      'June 2026, 6,505, over budget',
      'July 2026, 5,600, nearly all of the budget',
      'August 2026, 6,580, over budget',
      'September 2026, 7,175, over budget',
      'October 2026, 2,770, within budget',
    ]) {
      expect(find.bySemanticsLabel(spoken), findsOneWidget, reason: spoken);
    }

    // October's Snacks, newest first.
    final october = await snacksOf(tester, db, 2026, 10);
    final rows = tester.widgetList<CategoryExpenseRow>(find.byType(CategoryExpenseRow)).toList();
    expect(rows.map((r) => r.expense.id), october.map((e) => e.id));
    expect(rows.first.title, october.first.note.isEmpty ? 'Snacks' : october.first.note);
    await closeApp(tester, db);
  });

  testWidgets('the arrows change the month, and "This month" comes back in one tap', (tester) async {
    final db = await open(tester, Routes.budget(_snacks));
    await tap(tester, find.bySemanticsLabel('Previous month'));
    expect(find.text('September 2026'), findsOneWidget);
    expect(find.text('7,175'), findsNWidgets(2));
    expect(find.text('of 6,000 · 120% used'), findsOneWidget);
    expect(find.text('September'), findsOneWidget, reason: "the card's title: this year's month");
    expect(find.text('Went over'), findsOneWidget);
    expect(figure('1,175 over'), findsOneWidget);
    expect(note('Spent about 239 a day'), findsOneWidget);
    expect(nowPill(), findsOneWidget);
    // The six months end with September now: April is in, October out.
    expect(find.bySemanticsLabel(RegExp('^April 2026, ')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^October 2026, ')), findsNothing);

    await tap(tester, nowPill());
    expect(find.text('October 2026'), findsOneWidget);
    expect(nowPill(), findsNothing);

    await tap(tester, find.bySemanticsLabel('Next month'));
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text('Not started'), findsOneWidget);
    expect(figure('6,000 to spend'), findsOneWidget);
    expect(note('Starts November 1'), findsOneWidget);
    expect(find.text('Nothing spent on Snacks in November.'), findsOneWidget);
    await closeApp(tester, db);
  });

  testWidgets('a swipe changes the month: finger to the right shows the one before', (tester) async {
    final db = await open(tester, Routes.budget(_snacks));
    await tester.dragFrom(const Offset(30, 420), const Offset(300, 0));
    await settle(tester);
    expect(find.text('September 2026'), findsOneWidget);
    expect(tester.widget<SlideSwitcher>(find.byType(SlideSwitcher)).forward, isFalse);
    await tester.dragFrom(const Offset(330, 420), const Offset(-300, 0));
    await settle(tester);
    expect(find.text('October 2026'), findsOneWidget);
    expect(tester.widget<SlideSwitcher>(find.byType(SlideSwitcher)).forward, isTrue);
    await closeApp(tester, db);
  });

  testWidgets("it opens on the month of the expense it came from; another year's month says its year", (tester) async {
    final db = await open(tester, Routes.budget(_snacks, day: dayOf(2025, 12, 5)));
    // The month card and the ring card's title.
    expect(find.text('December 2025'), findsNWidgets(2));
    expect(nowPill(), findsOneWidget);
    expect(find.text('7,130'), findsNWidgets(2));
    await closeApp(tester, db);
  });

  testWidgets('a tap on a month of the chart opens it; the month shown stays', (tester) async {
    final db = await open(tester, Routes.budget(_snacks));
    await tap(tester, find.bySemanticsLabel('October 2026, 2,770, within budget'));
    expect(find.text('October 2026'), findsOneWidget, reason: 'the month shown: nothing to open');

    await tap(tester, find.bySemanticsLabel('May 2026, 4,175, within budget'));
    expect(find.text('May 2026'), findsOneWidget);
    expect(find.text('4,175'), findsWidgets);
    expect(find.text('May'), findsWidgets);
    expect(find.text('Stayed within'), findsOneWidget);
    expect(figure('1,825 left over'), findsOneWidget);
    expect(tester.widget<SlideSwitcher>(find.byType(SlideSwitcher)).forward, isFalse);
    await closeApp(tester, db);
  });

  testWidgets('an expense opens its details', (tester) async {
    final db = await open(tester, Routes.budget(_snacks));
    final first = tester.widget<CategoryExpenseRow>(find.byType(CategoryExpenseRow).first);
    await tap(tester, find.byType(CategoryExpenseRow).first);
    expect(tester.widget<ExpenseDetailsScreen>(find.byType(ExpenseDetailsScreen)).expenseId, first.expense.id);
    await closeApp(tester, db);
  });

  testWidgets("Edit budget changes the budget of the page's pocket, not the one in use", (tester) async {
    final db = await sampleDatabase(tester);
    final pockets = await addSamplePockets(tester, db);
    await budget(tester, db, 1, _snacks, 6000);
    await budget(tester, db, pockets.business, _snacks, 2000);
    await pumpApp(
      tester,
      db: db,
      location: Routes.budget(_snacks, pocket: pockets.business),
    );
    await boardHeight(tester, 2400);
    expect(find.text('Monthly budget · \u{1F4BC} Business'), findsOneWidget);
    expect(find.text('of 2,000 · 0% used'), findsOneWidget);

    await tap(tester, find.text('Edit budget'));
    final form = tester.widget<CategoryFormScreen>(find.byType(CategoryFormScreen));
    expect((form.categoryId, form.pocketId), (_snacks, pockets.business));
    expect(find.textContaining('Only for \u{1F4BC} Business'), findsOneWidget);
    final field = tester.widget<EditableText>(find.byType(EditableText).at(1));
    expect(field.controller.text, '2,000', reason: "Business's budget, not Personal's");
    await tester.enterText(find.byType(EditableText).at(1), '2500');
    await settle(tester);
    await tap(tester, find.widgetWithText(Pill, 'Save'));

    expect(find.byType(BudgetScreen), findsOneWidget);
    expect(find.text('of 2,500 · 0% used'), findsOneWidget);
    final repo = BudgetsRepo(db);
    expect(await tester.runAsync(() => repo.get(pockets.business, _snacks)), 250000);
    expect(await tester.runAsync(() => repo.get(1, _snacks)), 600000);
    await closeApp(tester, db);
  });

  testWidgets('no budget: it says so, and "Set a budget" opens the form', (tester) async {
    final db = await open(tester, Routes.budget(_snacks), withBudget: false);
    expect(find.text('No budget'), findsOneWidget);
    expect(find.text('Snacks has no monthly budget.'), findsOneWidget);
    expect(find.text('Last 6 months'), findsNothing);
    expect(find.byType(CategoryExpenseRow), findsWidgets, reason: 'the expenses still show');

    await tap(tester, find.text('Set a budget'));
    final form = tester.widget<CategoryFormScreen>(find.byType(CategoryFormScreen));
    expect((form.categoryId, form.pocketId), (_snacks, 1));
    await closeApp(tester, db);
  });

  testWidgets('an unknown category or pocket shows a message', (tester) async {
    var db = await open(tester, Routes.budget(999));
    expect(find.text('Category not found'), findsOneWidget);
    await closeApp(tester, db);
    db = await open(tester, Routes.budget(_snacks, pocket: 999));
    expect(find.text('Pocket not found'), findsOneWidget);
    await closeApp(tester, db);
  });

  group('Add and Edit expense', () {
    Finder tile(String name) => find.ancestor(of: find.text(name).first, matching: find.byType(CategoryTile));

    testWidgets('holding a ringed tile opens its budget page; a tap still picks it', (tester) async {
      final db = await open(tester, Routes.add());
      await tester.longPress(tile('Snacks'));
      await settle(tester);
      final page = tester.widget<BudgetScreen>(find.byType(BudgetScreen));
      expect((page.categoryId, page.pocketId, page.day), (_snacks, 1, dayOf(2026, 10, 18)));
      appContainer(tester).read(routerProvider).pop();
      await settle(tester);
      expect(find.byType(AddScreen), findsOneWidget);

      // Holding did not pick Snacks.
      int? picked() => tester.widget<CategoryGrid>(find.byType(CategoryGrid)).selectedId;
      expect(picked(), isNull);

      // A tile without a ring: a hold picks it, as it always did.
      await tester.longPress(tile('Groceries'));
      await settle(tester);
      expect(find.byType(BudgetScreen), findsNothing);
      expect(picked(), _groceries);

      await tap(tester, tile('Snacks'));
      expect(find.byType(BudgetScreen), findsNothing);
      expect(picked(), _snacks);
      await closeApp(tester, db);
    });

    testWidgets("on Edit expense the page opens on the expense's month", (tester) async {
      final db = await sampleDatabase(tester);
      await budget(tester, db, 1, _snacks, 6000);
      final september = (await snacksOf(tester, db, 2026, 9)).first;
      await pumpApp(tester, db: db, location: Routes.editExpense(september.id));
      await tester.longPress(tile('Snacks'));
      await settle(tester);
      final page = tester.widget<BudgetScreen>(find.byType(BudgetScreen));
      expect((page.categoryId, page.pocketId, page.day), (_snacks, 1, september.day));
      expect(find.text('September 2026'), findsOneWidget);
      await closeApp(tester, db);
    });
  });
}
