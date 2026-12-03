import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/data/budgets_repo.dart';
import 'package:spill_the_bills/data/expenses_repo.dart';
import 'package:spill_the_bills/features/add/add_screen.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/state/providers.dart';
import 'package:spill_the_bills/theme/symbols.dart';

import '../../support/add_support.dart';
import '../../support/board.dart';
import '../../support/shots.dart';
import '../../support/test_db.dart';

/// Seeded default category id.
const int _snacks = 2;

/// Expenses, with [add] held until [gate] opens (when there is one).
class _SlowExpenses extends ExpensesRepo {
  _SlowExpenses(super.db) : super(clock: Clock.fixed(mockupNow));

  Completer<void>? gate;

  @override
  Future<int> add({
    required int pocketId,
    required int categoryId,
    required int amount,
    required int day,
    String note = '',
    String? photoPath,
  }) async {
    await gate?.future;
    return super.add(
      pocketId: pocketId,
      categoryId: categoryId,
      amount: amount,
      day: day,
      note: note,
      photoPath: photoPath,
    );
  }
}

/// Add and Edit expense: fixes from the app review of 2026-12-03.
void main() {
  setUpAll(loadShotFonts);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> keys(WidgetTester tester, String typed) async {
    for (final k in typed.split(' ')) {
      await tester.tap(find.text(k).last);
      await tester.pump();
    }
    await settle(tester);
  }

  /// Whether the soft keyboard would be open: a text field has focus.
  bool aFieldHasFocus(WidgetTester tester) =>
      tester.widgetList<EditableText>(find.byType(EditableText)).any((field) => field.focusNode.hasFocus);

  testWidgets('after the title is typed, the day and pocket pickers do not bring the keyboard back', (tester) async {
    final db = openTestDatabase();
    await addSamplePockets(tester, db);
    await pumpApp(tester, db: db, location: Routes.add());
    await tap(tester, find.text('Snacks'));

    Future<void> typeTitle() async {
      await tester.showKeyboard(find.byType(EditableText).first);
      await settle(tester);
      expect(aFieldHasFocus(tester), isTrue);
    }

    await typeTitle();
    await tap(tester, find.text('Today'));
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(aFieldHasFocus(tester), isFalse, reason: 'after the day picker');

    await typeTitle();
    await tap(tester, find.text('Personal'));
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(aFieldHasFocus(tester), isFalse, reason: 'after the pocket sheet');
    await closeApp(tester, db);
  });

  testWidgets('editing an expense of another pocket: the budget toast names that pocket', (tester) async {
    final db = openTestDatabase();
    final pockets = await addSamplePockets(tester, db);
    final id = await tester.runAsync(() async {
      await BudgetsRepo(db).set(pockets.business, _snacks, 500000);
      await ExpensesRepo(
        db,
      ).add(pocketId: pockets.business, categoryId: _snacks, amount: 300000, day: dayOf(2026, 10, 3));
      return ExpensesRepo(
        db,
      ).add(pocketId: pockets.business, categoryId: _snacks, amount: 10000, day: dayOf(2026, 10, 18));
    });
    await pumpApp(tester, db: db, location: Routes.editExpense(id!));
    expect(appContainer(tester).read(currentPocketIdProvider), isNot(pockets.business));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byIcon(Symbols.backspace_rounded));
      await tester.pump();
    }
    await keys(tester, '2 5 0 0');
    await tap(tester, find.text('Save'));
    expect(find.text('Snacks is 500 over budget'), findsOneWidget);
    expect(find.text('5,500 of 5,000 spent this month in Business'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await closeApp(tester, db);
  });

  testWidgets('Cancel while Save is still saving: one expense, and the screen closes', (tester) async {
    final db = openTestDatabase();
    final repo = _SlowExpenses(db)..gate = Completer<void>();
    await pumpApp(tester, db: db, location: Routes.add(), overrides: [expensesRepoProvider.overrideWithValue(repo)]);
    await tap(tester, find.text('Snacks'));
    await keys(tester, '5 0');
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Discard this expense?'), findsNothing, reason: 'it is being saved');
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Discard this expense?'), findsNothing, reason: 'Back too');

    repo.gate!.complete();
    await settleFor(tester);
    expect(find.byType(AddScreen), findsNothing);
    final rows = await tester.runAsync(() => db.select(db.expenses).get());
    expect(rows, hasLength(1));
    await tester.pump(const Duration(seconds: 6));
    await closeApp(tester, db);
  });
}
