import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/data/expenses_repo.dart';
import 'package:spill_the_bills/data/occasions_repo.dart';
import 'package:spill_the_bills/data/pockets_repo.dart';
import 'package:spill_the_bills/features/all_expenses/all_expenses_logic.dart';
import 'package:spill_the_bills/features/all_expenses/all_expenses_screen.dart';
import 'package:spill_the_bills/features/charts/chart_parts.dart';
import 'package:spill_the_bills/features/expense/details_screen.dart';
import 'package:spill_the_bills/features/home/home_list.dart';
import 'package:spill_the_bills/features/home/home_screen.dart';
import 'package:spill_the_bills/features/occasions/occasion_screen.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/state/settings.dart';
import 'package:spill_the_bills/widgets/kit.dart';

import '../../support/board.dart';
import '../../support/nav.dart';
import '../../support/occasion_samples.dart';
import '../../support/pocket_samples.dart' as samples;
import '../../support/shots.dart';
import '../../support/test_db.dart';

Pocket _place(int id, String name, {int? groupId}) => Pocket(
  id: id,
  name: name,
  emoji: '👛',
  sortOrder: id,
  isDefault: id == 1,
  createdAt: DateTime(2026),
  groupId: groupId,
  finishedAt: null,
);

Expense _spent(int id, int pocketId, int amount) => Expense(
  id: id,
  pocketId: pocketId,
  categoryId: 1,
  amount: amount,
  note: '',
  day: dayOf(2026, 10, 1),
  createdAt: DateTime(2026, 10, 1),
  updatedAt: DateTime(2026, 10, 1),
);

/// What the month card says: "October 2026: 51,955, 71 expenses, …".
Finder _monthCard(String start) => find.bySemanticsLabel(RegExp('^Choose month, ${RegExp.escape(start)}'));

void main() {
  setUpAll(loadShotFonts);

  group('how a month is split', () {
    final personal = _place(1, 'Personal');
    final business = _place(2, 'Business');
    final cox = _place(3, "Cox's Bazar", groupId: 1);
    final wedding = _place(4, "Niece's wedding", groupId: 2);
    final picnic = _place(5, 'A picnic', groupId: 1);
    final places = {for (final p in [personal, business, cox, wedding, picnic]) p.id: p};

    test('pockets in their order, then occasions, the costliest first', () {
      final shares = placeShares(
        [_spent(1, 4, 500), _spent(2, 3, 900), _spent(3, 2, 100), _spent(4, 1, 50), _spent(5, 3, 300)],
        pockets: [personal, business],
        places: places,
      );
      expect(shares.map((s) => (s.place.name, s.total)), [
        ('Personal', 50),
        ('Business', 100),
        ("Cox's Bazar", 1200),
        ("Niece's wedding", 500),
      ]);
    });

    test('a place with nothing spent is left out; equal occasions go by name', () {
      final shares = placeShares(
        [_spent(1, 4, 500), _spent(2, 5, 500), _spent(3, 2, 100)],
        pockets: [personal, business],
        places: places,
      );
      expect(shares.map((s) => s.place.name), ['Business', 'A picnic', "Niece's wedding"]);
      expect(placeShares(const [], pockets: [personal], places: places), isEmpty);
    });

    test('the card says how many of each', () {
      PlaceShare share(Pocket p) => (place: p, total: 100);
      expect(placesLine([share(personal)]), '1 pocket');
      expect(placesLine([share(personal), share(business)]), '2 pockets');
      expect(placesLine([share(personal), share(cox)]), '1 pocket, 1 occasion');
      expect(placesLine([share(personal), share(cox), share(wedding)]), '1 pocket, 2 occasions');
      expect(placesLine([share(cox), share(wedding)]), '2 occasions');
      expect(placesLine(const []), '');
    });
  });

  test('the month of everything: all pockets and occasions, newest first', () async {
    final db = openTestDatabase();
    addTearDown(db.close);
    final pockets = PocketsRepo(db);
    final occasions = OccasionsRepo(db, pockets: pockets, clock: Clock.fixed(DateTime(2026, 10, 10)));
    final expenses = ExpensesRepo(db);
    final business = await pockets.add(name: 'Business', emoji: '💼');
    final trip = await occasions.add(name: 'Trip', emoji: '🏖️', groupId: await occasions.groupNamed('Tour'));

    ExpenseDraft draft(int place, int day, int whole) =>
        ExpenseDraft(pocketId: place, categoryId: 1, amount: whole * 100, day: day);
    await expenses.addAll([
      draft(1, dayOf(2026, 10, 3), 10),
      draft(business, dayOf(2026, 10, 9), 20),
      draft(trip, dayOf(2026, 10, 31), 30),
      draft(trip, dayOf(2026, 9, 30), 40),
      draft(1, dayOf(2026, 11, 1), 50),
    ]);

    final october = await expenses.watchAllInRange(monthStart(2026, 10), monthEnd(2026, 10)).first;
    expect(october.map((e) => (e.pocketId, e.amount)), [(trip, 3000), (business, 2000), (1, 1000)]);
  });

  /// Personal's count and total of a month in the sample data.
  Future<({int count, int total})> personalMonth(WidgetTester tester, AppDatabase db, int year, int month) async {
    final rows = (await tester.runAsync(() => db.select(db.expenses).get()))!;
    final from = monthStart(year, month);
    final to = monthEnd(year, month);
    final inMonth = rows.where((e) => e.pocketId == 1 && e.day >= from && e.day <= to);
    return (count: inMonth.length, total: inMonth.fold<int>(0, (s, e) => s + e.amount));
  }

  /// The sample month with the four sample occasions, on All expenses.
  Future<AppDatabase> start(
    WidgetTester tester, {
    bool morePockets = false,
    double height = 1400,
    AppSettings settings = const AppSettings(),
  }) async {
    final db = await sampleDatabase(tester);
    await tester.runAsync(() => fillSampleOccasions(db));
    if (morePockets) await tester.runAsync(() => samples.addMockupPockets(db));
    await pumpApp(tester, db: db, location: Routes.allExpenses, settings: settings);
    await boardHeight(tester, height);
    return db;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> swipe(WidgetTester tester, double dx) async {
    await tester.dragFrom(Offset(dx > 0 ? 30 : 330, 420), Offset(dx, 0));
    await settle(tester);
  }

  List<ShareRow> shareRows(WidgetTester tester) => tester.widgetList<ShareRow>(find.byType(ShareRow)).toList();

  HomeExpenseRow rowOf(WidgetTester tester, String note) => tester.widget<HomeExpenseRow>(
    find.ancestor(of: find.text(note), matching: find.byType(HomeExpenseRow)),
  );

  Finder nowPill() => find.bySemanticsLabel('Back to this month');

  group('All expenses', () {
    testWidgets('the month counts every pocket and occasion', (tester) async {
      final db = await sampleDatabase(tester);
      final personal = await personalMonth(tester, db, 2026, 10);
      expect(personal.total, 3455500);
      await tester.runAsync(() => fillSampleOccasions(db));
      await pumpApp(tester, db: db, location: Routes.allExpenses);
      await boardHeight(tester, 1400);

      expect(find.byType(AllExpensesScreen), findsOneWidget);
      expect(tester.widget<AppNavBar>(find.byType(AppNavBar)).currentIndex, 1, reason: 'behind Insights');
      expect(find.text('October 2026'), findsOneWidget);
      // 34,555 of Personal, 12,400 of Cox's Bazar, 5,000 of the wedding.
      expect(find.text('51,955'), findsOneWidget);
      expect(find.text('${personal.count + 7} expenses, everything counted'), findsOneWidget);
      expect(nowPill(), findsNothing);
      await closeApp(tester, db);
    });

    testWidgets('"Where it went": the pocket, then the occasions with their groups', (tester) async {
      final db = await start(tester);
      expect(find.text('Where it went'), findsOneWidget);
      expect(find.text('1 pocket, 2 occasions'), findsOneWidget);
      expect(shareRows(tester).map((r) => (r.name, r.kind, r.amount, r.share)), [
        ('Personal', 'Pocket', '34,555', '66.5%'),
        ("Cox's Bazar", 'Tour', '12,400', '23.9%'),
        ("Niece's wedding", 'Gifts', '5,000', '9.6%'),
      ]);
      // The biggest has the full bar; the others are drawn against it.
      expect(shareRows(tester).first.fraction, 1);
      expect(shareRows(tester)[1].fraction, closeTo(12400 / 34555, 0.0001));
      expect(find.bySemanticsLabel("Cox's Bazar, Tour, 12,400, 23.9%"), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets("an occasion's expense says where it belongs; the only pocket's does not", (tester) async {
      final db = await start(tester);
      expect(rowOf(tester, 'Seafood dinner').tag, "\u{1F3D6}\u{FE0F} Cox's Bazar");
      expect(find.text("Snacks · \u{1F3D6}\u{FE0F} Cox's Bazar"), findsOneWidget);
      expect(rowOf(tester, 'Doctor visit').tag, isNull);
      await closeApp(tester, db);
    });

    testWidgets('with two or more pockets every expense says where it belongs', (tester) async {
      final db = await start(tester, morePockets: true);
      // 34,555 + 18,240 + 6,300 of the pockets, and 17,400 of the occasions.
      expect(find.text('76,495'), findsOneWidget);
      expect(find.text('3 pockets, 2 occasions'), findsOneWidget);
      expect(shareRows(tester).map((r) => (r.name, r.kind)), [
        ('Personal', 'Pocket'),
        ('Business', 'Pocket'),
        ('Family trip', 'Pocket'),
        ("Cox's Bazar", 'Tour'),
        ("Niece's wedding", 'Gifts'),
      ]);
      expect(rowOf(tester, 'Doctor visit').tag, endsWith(' Personal'));
      expect(rowOf(tester, 'Seafood dinner').tag, endsWith(" Cox's Bazar"));
      await closeApp(tester, db);
    });

    testWidgets('the arrows change the month, and "This month" comes back in one tap', (tester) async {
      final db = await start(tester);
      await tap(tester, find.bySemanticsLabel('Previous month'));
      expect(find.text('September 2026'), findsOneWidget);
      expect(find.text('45,220'), findsWidgets);
      expect(find.text('1 pocket'), findsOneWidget);
      expect(nowPill(), findsOneWidget);
      expect(find.text('This month'), findsOneWidget);

      await tap(tester, find.bySemanticsLabel('Previous month'));
      expect(find.text('August 2026'), findsOneWidget);
      // The colleague's birthday (finished since) was in August.
      expect(find.text('1 pocket, 1 occasion'), findsOneWidget);
      expect(shareRows(tester).last.name, "Colleague's birthday");

      await tap(tester, nowPill());
      expect(find.text('October 2026'), findsOneWidget);
      expect(find.text('51,955'), findsOneWidget);
      expect(nowPill(), findsNothing);

      await tap(tester, find.bySemanticsLabel('Next month'));
      expect(find.text('November 2026'), findsOneWidget);
      expect(nowPill(), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('a swipe changes the month: finger to the right shows the one before', (tester) async {
      final db = await start(tester);
      await swipe(tester, 300);
      expect(find.text('September 2026'), findsOneWidget);
      expect(tester.widget<SlideSwitcher>(find.byType(SlideSwitcher)).forward, isFalse);
      await swipe(tester, -300);
      expect(find.text('October 2026'), findsOneWidget);
      expect(tester.widget<SlideSwitcher>(find.byType(SlideSwitcher)).forward, isTrue);
      await swipe(tester, -300);
      expect(find.text('November 2026'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets("the month's name opens the month pop-up", (tester) async {
      final db = await sampleDatabase(tester);
      final march = await personalMonth(tester, db, 2026, 3);
      await tester.runAsync(() => fillSampleOccasions(db));
      await pumpApp(tester, db: db, location: Routes.allExpenses);
      await boardHeight(tester, 1400);

      await tap(tester, _monthCard('October 2026: 51,955'));
      expect(find.text('Month to show'), findsOneWidget);
      await tap(tester, find.text('Mar'));
      await tap(tester, find.text('Confirm'));
      expect(find.text('March 2026'), findsOneWidget);
      // Sajek Valley is finished: its 9 expenses (8,650) still count in March.
      expect(find.text('${march.count + 9} expenses, everything counted'), findsOneWidget);
      expect(_monthCard('March 2026'), findsOneWidget);
      expect(find.text('1 pocket, 1 occasion'), findsOneWidget);
      expect(shareRows(tester).last.name, 'Sajek Valley');
      expect(shareRows(tester).last.amount, '8,650');
      expect(nowPill(), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets("a screen reader can open the month pop-up from the month's name", (tester) async {
      final handle = tester.ensureSemantics();
      final db = await sampleDatabase(tester);
      await pumpApp(tester, db: db, location: Routes.allExpenses);
      await boardHeight(tester, 1400);

      final card = find.bySemanticsLabel(RegExp('^Choose month, October 2026'));
      expect(tester.getSemantics(card), containsSemantics(isButton: true, hasTapAction: true));
      tester.semantics.tap(find.semantics.byLabel(RegExp('^Choose month, October 2026')));
      await settle(tester);
      expect(find.text('Month to show'), findsOneWidget);
      handle.dispose();
      await closeApp(tester, db);
    });

    testWidgets('a month with nothing says so', (tester) async {
      final db = openTestDatabase();
      await pumpApp(tester, db: db, location: Routes.allExpenses);
      expect(_monthCard('October 2026: 0, Nothing spent'), findsOneWidget);
      expect(find.text('Nothing spent in October'), findsOneWidget);
      expect(find.textContaining('Tap + to add'), findsOneWidget);
      expect(find.text('Where it went'), findsNothing);
      expect(find.byType(DayCard), findsNothing);

      await tap(tester, find.bySemanticsLabel('Next month'));
      expect(find.text('Nothing spent in November'), findsOneWidget);
      expect(find.textContaining('Swipe or pick'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('a row opens its details; holding it offers Edit and Delete', (tester) async {
      final db = await start(tester);
      await tester.longPress(find.text('Shell crafts'));
      await settle(tester);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      await tester.tapAt(const Offset(4, 4));
      await settle(tester);
      await tap(tester, find.text('Shell crafts'));
      expect(find.byType(ExpenseDetailsScreen), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('deleting an expense here takes it out of the month', (tester) async {
      final db = await start(tester);
      await tester.longPress(find.text('Shell crafts'));
      await settle(tester);
      await tap(tester, find.text('Delete'));
      expect(find.text('Delete this expense?'), findsOneWidget);
      expect(find.text('Shell crafts · 950'), findsOneWidget);
      await tap(tester, find.text('Delete'));
      await settleFor(tester, rounds: 3);
      expect(find.text('Shell crafts'), findsNothing);
      expect(find.text('Expense deleted'), findsOneWidget);
      // 950 less, in the month and in Cox's Bazar.
      expect(find.text('51,005'), findsOneWidget);
      expect(shareRows(tester)[1].amount, '11,450');
      hideToast();
      await settleFor(tester, rounds: 3);
      await closeApp(tester, db);
    });

    testWidgets("an occasion's row opens the occasion; a pocket's row stays", (tester) async {
      final db = await start(tester);
      await tester.tap(find.byWidgetPredicate((w) => w is ShareRow && w.name == 'Personal'));
      await settle(tester);
      expect(find.byType(OccasionScreen), findsNothing);

      await tap(tester, find.byWidgetPredicate((w) => w is ShareRow && w.name == "Cox's Bazar"));
      expect(find.byType(OccasionScreen), findsOneWidget);
      expect(find.text('Spent so far'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byType(OccasionScreen), findsNothing);
      expect(find.text('October 2026'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('Insights offers it, it keeps its month, and Back goes Home', (tester) async {
      final db = await sampleDatabase(tester);
      await tester.runAsync(() => fillSampleOccasions(db));
      await pumpApp(tester, db: db);
      await openInsights(tester, 'All expenses');
      expect(find.byType(AllExpensesScreen), findsOneWidget);
      expect(find.text('51,955'), findsOneWidget);

      await tap(tester, find.bySemanticsLabel('Previous month'));
      await tapTab(tester, 'Home');
      await openInsights(tester, 'All expenses');
      expect(find.text('September 2026'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
      expect(find.byType(AllExpensesScreen).hitTestable(), findsNothing);
      await closeApp(tester, db);
    });

    testWidgets('fits a phone, also at the largest text', (tester) async {
      final db = await start(
        tester,
        height: 780,
        settings: AppSettings(textScale: textScaleSteps.last),
      );
      expect(find.text('Where it went'), findsOneWidget);
      // To the last day of the month and back: nothing overflows on the way.
      final list = find.descendant(of: find.byType(AllExpensesScreen), matching: find.byType(Scrollable)).first;
      await tester.fling(list, const Offset(0, -4000), 8000);
      await settle(tester);
      expect(tester.takeException(), isNull);
      await closeApp(tester, db);
    });
  });
}
