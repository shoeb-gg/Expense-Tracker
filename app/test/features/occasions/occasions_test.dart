import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/core/format.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/data/expenses_repo.dart';
import 'package:spill_the_bills/data/occasions_repo.dart';
import 'package:spill_the_bills/data/pockets_repo.dart';
import 'package:spill_the_bills/features/add/add_screen.dart';
import 'package:spill_the_bills/features/expense/details_screen.dart';
import 'package:spill_the_bills/features/home/home_screen.dart';
import 'package:spill_the_bills/features/home/home_state.dart';
import 'package:spill_the_bills/features/home/pocket_button.dart';
import 'package:spill_the_bills/features/home/pocket_switch.dart';
import 'package:spill_the_bills/features/occasions/occasion_form_screen.dart';
import 'package:spill_the_bills/features/occasions/occasion_group_screen.dart';
import 'package:spill_the_bills/features/occasions/occasion_logic.dart';
import 'package:spill_the_bills/features/occasions/occasion_screen.dart';
import 'package:spill_the_bills/features/occasions/occasions_screen.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/widgets/kit.dart';

import '../../support/add_support.dart';
import '../../support/board.dart';
import '../../support/occasion_samples.dart';
import '../../support/shots.dart';
import '../../support/test_db.dart';

Pocket _occasion({DateTime? finishedAt, DateTime? createdAt}) => Pocket(
  id: 5,
  name: "Cox's Bazar",
  emoji: '🏖️',
  sortOrder: 0,
  isDefault: false,
  createdAt: createdAt ?? DateTime(2026, 10, 16),
  groupId: 1,
  finishedAt: finishedAt,
);

void main() {
  setUpAll(loadShotFonts);

  const fmt = AmountFormat(showDecimals: false);
  final today = dayOf(2026, 10, 18);
  int oct(int d) => dayOf(2026, 10, d);

  group('the words of an occasion', () {
    test("a group's line in the pocket panel", () {
      expect(occasionGroupSoFar(open: 1, total: 0, format: fmt), '1 open · nothing spent yet');
      expect(occasionGroupSoFar(open: 2, total: 1240000, format: fmt), '2 open · 12,400 so far');
      expect(occasionGroupSoFar(open: 1, total: 500, format: fmt, mask: '•••'), '1 open · ••• so far');
    });

    test('the groups with an open occasion, in the order they were made', () {
      final tour = OccasionGroup(id: 1, name: 'Tour', sortOrder: 0, createdAt: DateTime(2026));
      final gifts = OccasionGroup(id: 2, name: 'Gifts', sortOrder: 1, createdAt: DateTime(2026));
      final family = OccasionGroup(id: 3, name: 'Family', sortOrder: 2, createdAt: DateTime(2026));
      Pocket open(int id, int group, String emoji) => _occasion().copyWith(id: id, groupId: Value(group), emoji: emoji);
      // Newest first, as openOccasionsProvider gives them.
      final groups = groupsWithOpen([tour, gifts, family], [open(9, 2, '💍'), open(8, 1, '🚆'), open(7, 1, '🏖️')]);
      expect([for (final g in groups) g.group.name], ['Tour', 'Gifts']);
      expect([for (final o in groups.first.open) o.emoji], ['🚆', '🏖️']);
      // An occasion whose group has not loaded yet is left out.
      expect(groupsWithOpen(const [], [open(9, 2, '💍')]), isEmpty);
    });

    test('after those, the two groups finished last, with all their occasions', () {
      // The user, 2026-12-03: a finished trip left the panel with no group.
      OccasionGroup group(int id, String name) =>
          OccasionGroup(id: id, name: name, sortOrder: id, createdAt: DateTime(2026));
      final tour = group(1, 'Tour');
      final gifts = group(2, 'Gifts');
      final family = group(3, 'Family');
      final work = group(4, 'Work');
      Pocket finished(int id, int g, String emoji, DateTime at) =>
          _occasion().copyWith(id: id, groupId: Value(g), emoji: emoji, finishedAt: Value(at));
      final occasions = [
        _occasion().copyWith(id: 20, groupId: const Value(1), emoji: '🚆'), // open: Tour is listed above
        finished(19, 4, '💼', DateTime(2026, 9, 2)),
        finished(18, 3, '🏡', DateTime(2026, 6, 1)),
        finished(17, 2, '🎂', DateTime(2026, 8, 13)),
        finished(16, 2, '💍', DateTime(2026, 2, 1)),
        finished(15, 1, '⛰️', DateTime(2026, 11, 30)),
      ];
      final groups = latestFinishedGroups([tour, gifts, family, work], occasions);
      expect([for (final g in groups) g.group.name], ['Work', 'Gifts']);
      // Newest first, as the occasions come: the emoji is the newest one's.
      expect([for (final o in groups[1].occasions) o.emoji], ['🎂', '💍']);
      expect(latestFinishedGroups([tour, gifts], [occasions.first]), isEmpty);
    });

    test("a finished group's line in the pocket panel", () {
      expect(occasionGroupFinished(total: 5003000, format: fmt), 'Finished · 50,030 in all');
      expect(occasionGroupFinished(total: 0, format: fmt), 'Finished · nothing spent');
      expect(occasionGroupFinished(total: 500, format: fmt, mask: '•••'), 'Finished · ••• in all');
    });

    test('when it was: days this month, months before that', () {
      String when(int? first, int? last, {bool open = true}) =>
          occasionWhen(first: first, last: last, today: today, open: open);
      expect(when(oct(16), oct(18)), 'Oct 16 to 18');
      expect(when(dayOf(2026, 9, 28), oct(3)), 'Sep 28 to Oct 3');
      expect(when(oct(10), oct(10)), 'Since Oct 10');
      expect(when(oct(10), oct(10), open: false), 'Oct 10');
      expect(when(dayOf(2026, 3, 7), dayOf(2026, 3, 9), open: false), 'Mar 2026');
      expect(when(dayOf(2026, 3, 28), dayOf(2026, 4, 2), open: false), 'Mar to Apr 2026');
      expect(when(dayOf(2025, 12, 28), dayOf(2026, 1, 3), open: false), 'Dec 2025 to Jan 2026');
      expect(when(null, null), 'Nothing spent yet');
      expect(when(null, null, open: false), 'No expenses');
    });

    test('the line under the total', () {
      String line(Pocket o, int? first, int? last, int count) =>
          occasionStatusLine(occasion: o, first: first, last: last, count: count, today: today, format: fmt);
      expect(line(_occasion(), oct(16), oct(18), 5), 'Open · Oct 16 to 18 · 5 expenses');
      expect(line(_occasion(), oct(10), oct(10), 1), 'Open · since Oct 10 · 1 expense');
      expect(
        line(_occasion(finishedAt: DateTime(2026, 3, 20)), dayOf(2026, 3, 7), dayOf(2026, 3, 9), 9),
        'Finished · Mar 2026 · 9 expenses',
      );
      expect(line(_occasion(createdAt: DateTime(2026, 10, 18, 9)), null, null, 0), 'Open · started today');
      expect(line(_occasion(), null, null, 0), 'Open · started Oct 16');
      expect(line(_occasion(finishedAt: DateTime(2026, 10, 17)), null, null, 0), 'Finished · no expenses');
    });

    test('what it cost so far, in a row', () {
      expect(occasionSoFar(group: 'Tour', total: 1240000, format: fmt), 'Tour · 12,400 so far');
      expect(occasionSoFar(group: 'Tour', total: 0, format: fmt), 'Tour · nothing spent yet');
      expect(occasionSoFar(group: 'Tour', total: 1240000, format: fmt, mask: maskedAmount), 'Tour · •••••• so far');
      expect(occasionSoFar(group: '', total: 0, format: fmt), 'Nothing spent yet');
    });

    test('a new one starts with the first emoji no open occasion uses', () {
      expect(firstOccasionEmoji(const []), '🏖️');
      expect(firstOccasionEmoji(const ['🏖️', '🎁']), '🎉');
      expect(firstOccasionEmoji(occasionStartEmojis), '🏖️');
    });
  });

  group('stored like pockets, listed apart', () {
    late AppDatabase db;
    late PocketsRepo pockets;
    late OccasionsRepo repo;
    late ExpensesRepo expenses;

    setUp(() {
      db = openTestDatabase();
      pockets = PocketsRepo(db);
      repo = OccasionsRepo(db, pockets: pockets, clock: Clock.fixed(DateTime(2026, 10, 18, 10)));
      expenses = ExpensesRepo(db);
    });
    tearDown(() => db.close());

    test('an occasion is not among the pockets, and a pocket not among the occasions', () async {
      final tour = await repo.groupNamed('Tour');
      final id = await repo.add(name: "Cox's Bazar", emoji: '🏖️', groupId: tour);
      expect((await pockets.all()).map((p) => p.name), ['Personal']);
      expect((await repo.all()).map((p) => p.name), ["Cox's Bazar"]);
      expect((await pockets.get(id))?.groupId, tour);
    });

    test('a group is found whatever the case, else made', () async {
      final tour = await repo.groupNamed('Tour');
      expect(await repo.groupNamed(' tour '), tour);
      final gifts = await repo.groupNamed('Gifts');
      expect(gifts, isNot(tour));
      expect((await repo.groups()).map((g) => g.name), ['Tour', 'Gifts']);
    });

    test('finish and open again', () async {
      final id = await repo.add(name: 'Trip', emoji: '🏖️', groupId: await repo.groupNamed('Tour'));
      expect((await repo.all()).single.finishedAt, isNull);
      await repo.finish(id);
      expect((await repo.all()).single.finishedAt, DateTime(2026, 10, 18, 10));
      await repo.reopen(id);
      expect((await repo.all()).single.finishedAt, isNull);
    });

    test('finish leaves a real pocket alone', () async {
      final personal = (await pockets.defaultPocket()).id;
      await repo.finish(personal);
      expect((await pockets.get(personal))?.finishedAt, isNull);
    });

    test('a name is taken whatever the case, by occasions only', () async {
      final id = await repo.add(name: 'Trip', emoji: '🏖️', groupId: await repo.groupNamed('Tour'));
      expect(await repo.nameExists(' trip'), isTrue);
      expect(await repo.nameExists('trip', exceptId: id), isFalse);
      expect(await repo.nameExists('Personal'), isFalse);
    });

    test('moving the last occasion out of a group removes the group', () async {
      final tour = await repo.groupNamed('Tour');
      final id = await repo.add(name: 'Trip', emoji: '🏖️', groupId: tour);
      final gifts = await repo.groupNamed('Gifts');
      final trip = (await repo.all()).single;
      await repo.update(trip.copyWith(name: 'Ring', groupId: Value(gifts)));
      expect((await repo.groups()).map((g) => g.name), ['Gifts']);
      expect((await pockets.get(id))?.name, 'Ring');
    });

    test('deleting an occasion deletes its expenses and its empty group', () async {
      final id = await repo.add(name: 'Trip', emoji: '🏖️', groupId: await repo.groupNamed('Tour'));
      await expenses.add(pocketId: id, categoryId: 2, amount: 5000, day: today);
      await expenses.add(pocketId: id, categoryId: 3, amount: 7000, day: today);
      expect(await repo.delete(id), 2);
      expect(await repo.all(), isEmpty);
      expect(await repo.groups(), isEmpty);
      expect(await expenses.count(id), 0);
    });

    test('the first and last day of every place that has expenses', () async {
      final ids = await fillSampleOccasions(db);
      final spans = await expenses.watchDaySpans().first;
      expect(spans[ids.cox], (first: oct(16), last: oct(18)));
      expect(spans[ids.wedding], (first: oct(10), last: oct(10)));
      expect(spans[ids.sajek], (first: dayOf(2026, 3, 7), last: dayOf(2026, 3, 9)));
      expect(spans.containsKey(1), isFalse);
    });
  });

  /// The sample month, with the four sample occasions (or only the two
  /// finished ones, or none), and the app on [location].
  Future<(AppDatabase, SampleOccasions)> start(
    WidgetTester tester, {
    String location = Routes.home,
    bool occasions = true,
    bool open = true,
    double? height,
  }) async {
    final db = await sampleDatabase(tester);
    var ids = (cox: -1, wedding: -1, sajek: -1, birthday: -1);
    if (occasions) ids = (await tester.runAsync(() => fillSampleOccasions(db, open: open)))!;
    await pumpApp(tester, db: db, location: location);
    if (height != null) await boardHeight(tester, height);
    return (db, ids);
  }

  // The ids fillSampleOccasions gives (Personal is 1).
  const sajek = 2;
  const cox = 5;

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> keys(WidgetTester tester, String digits) async {
    for (final k in digits.split('')) {
      await tester.tap(find.text(k).last);
      await tester.pump();
    }
    await settle(tester);
  }

  Finder inPanel(String text) => find.descendant(of: find.byType(PocketSwitchPanel), matching: find.text(text));

  /// Whether the form's group chip [label] is the chosen one.
  bool chosen(WidgetTester tester, String label) =>
      tester.widget<Pressable>(find.ancestor(of: find.text(label), matching: find.byType(Pressable)).first).selected ??
      false;

  group('Home', () {
    testWidgets('no card while no occasion is open', (tester) async {
      final (db, _) = await start(tester, open: false);
      expect(find.text('Occasions'), findsNothing);
      expect(find.text('34,555'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('open occasions show at the top, and stay out of the month total', (tester) async {
      final (db, _) = await start(tester);
      expect(find.text('Occasions'), findsOneWidget);
      expect(find.text('2 open'), findsOneWidget);
      expect(find.text('Tour · 12,400 so far'), findsOneWidget);
      expect(find.text('Gifts · 5,000 so far'), findsOneWidget);
      // The newest first.
      expect(
        tester.getTopLeft(find.text("Cox's Bazar")).dy,
        lessThan(tester.getTopLeft(find.text("Niece's wedding")).dy),
      );
      // The month of the pocket is what it was without them.
      expect(find.text('34,555'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('the eye hides what they cost too', (tester) async {
      final (db, _) = await start(tester);
      await tap(tester, find.bySemanticsLabel('Hide total'));
      expect(find.text('Tour · $maskedAmount so far'), findsOneWidget);
      expect(find.text('Tour · 12,400 so far'), findsNothing);
      await closeApp(tester, db);
    });

    testWidgets('the card is on this month only', (tester) async {
      final (db, _) = await start(tester);
      appContainer(tester).read(homeMonthProvider.notifier).show((year: 2026, month: 9));
      await settle(tester);
      expect(find.text('Occasions'), findsNothing);
      await closeApp(tester, db);
    });

    testWidgets('Add on a row saves into that occasion, not into the pocket', (tester) async {
      final (db, ids) = await start(tester);
      await tap(tester, find.bySemanticsLabel(RegExp("Add an expense to Cox's Bazar")));
      expect(find.byType(AddScreen), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp("This expense will be saved in the occasion Cox's Bazar")), findsOneWidget);
      await tap(tester, find.text('Snacks'));
      await keys(tester, '250');
      await tap(tester, find.text('Save'));
      hideToast();
      await settleFor(tester, rounds: 3);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Tour · 12,650 so far'), findsOneWidget);
      expect(find.text('34,555'), findsOneWidget);
      expect(await tester.runAsync(() => ExpensesRepo(db).count(ids.cox)), 6);
      await closeApp(tester, db);
    });

    testWidgets('a row opens the occasion', (tester) async {
      final (db, _) = await start(tester);
      await tap(tester, find.text("Niece's wedding"));
      expect(find.byType(OccasionScreen), findsOneWidget);
      expect(find.text('Open · since Oct 10 · 2 expenses'), findsOneWidget);
      await closeApp(tester, db);
    });
  });

  group('the pocket button', () {
    testWidgets('offers occasions before there is one', (tester) async {
      final (db, _) = await start(tester, occasions: false);
      await tap(tester, find.byType(PocketButton));
      expect(inPanel('Occasions'), findsOneWidget);
      expect(inPanel('For a trip, a wedding gift and the like.'), findsOneWidget);
      // The pockets part is as it was.
      expect(inPanel('Add pocket'), findsOneWidget);
      expect(inPanel('Manage'), findsOneWidget);
      await tap(tester, inPanel('New occasion'));
      expect(find.byType(OccasionFormScreen), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('one card per group with an open occasion; a tap opens the group', (tester) async {
      final (db, _) = await start(tester);
      await tap(tester, find.byType(PocketButton));
      expect(inPanel('Tap one to open it.'), findsOneWidget);
      expect(inPanel('Tour'), findsOneWidget);
      expect(inPanel('1 open · 12,400 so far'), findsOneWidget);
      expect(inPanel('Gifts'), findsOneWidget);
      expect(inPanel('1 open · 5,000 so far'), findsOneWidget);
      expect(tester.getTopLeft(inPanel('Tour')).dy, lessThan(tester.getTopLeft(inPanel('Gifts')).dy));
      // The occasions themselves are not listed; a group wears the emoji of
      // its newest open one (Cox's Bazar, not the finished Sajek Valley).
      expect(inPanel("Cox's Bazar"), findsNothing);
      expect(inPanel("Niece's wedding"), findsNothing);
      expect(inPanel('🏖️'), findsOneWidget);
      expect(inPanel('⛰️'), findsNothing);
      await tap(tester, inPanel('Gifts'));
      expect(find.byType(PocketSwitchPanel), findsNothing);
      expect(find.byType(OccasionGroupScreen), findsOneWidget);
      expect(find.text("Niece's wedding"), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('with every occasion finished, the groups finished last are still there', (tester) async {
      final (db, _) = await start(tester, open: false);
      await tap(tester, find.byType(PocketButton));
      expect(inPanel('Tap one to open it.'), findsOneWidget);
      expect(inPanel('Gifts'), findsOneWidget);
      expect(inPanel('Finished · 1,500 in all'), findsOneWidget);
      expect(inPanel('🎂'), findsOneWidget);
      expect(inPanel('Tour'), findsOneWidget);
      expect(inPanel('Finished · 8,650 in all'), findsOneWidget);
      expect(inPanel('⛰️'), findsOneWidget);
      // The one finished last first.
      expect(tester.getTopLeft(inPanel('Gifts')).dy, lessThan(tester.getTopLeft(inPanel('Tour')).dy));
      await tap(tester, inPanel('Tour'));
      expect(find.byType(OccasionGroupScreen), findsOneWidget);
      expect(find.text('Sajek Valley'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('two open in one group: one card, both counted, the newest emoji', (tester) async {
      final db = await sampleDatabase(tester);
      await tester.runAsync(() async {
        await fillSampleOccasions(db);
        final repo = OccasionsRepo(db, pockets: PocketsRepo(db), clock: Clock.fixed(DateTime(2026, 10, 18)));
        final sylhet = await repo.add(name: 'Sylhet trip', emoji: '🚆', groupId: 1);
        await ExpensesRepo(db).add(pocketId: sylhet, categoryId: 3, amount: 60000, day: today, note: 'Train');
      });
      await pumpApp(tester, db: db);
      await tap(tester, find.byType(PocketButton));
      expect(inPanel('Tour'), findsOneWidget);
      expect(inPanel('2 open · 13,000 so far'), findsOneWidget);
      expect(inPanel('🚆'), findsOneWidget);
      expect(inPanel('🏖️'), findsNothing);
      await closeApp(tester, db);
    });

    testWidgets('the eye hides what a group cost', (tester) async {
      final (db, _) = await start(tester);
      await tap(tester, find.bySemanticsLabel('Hide total'));
      await tap(tester, find.byType(PocketButton));
      expect(inPanel('1 open · $maskedAmount so far'), findsNWidgets(2));
      await closeApp(tester, db);
    });

    testWidgets('All occasions opens the list', (tester) async {
      final (db, _) = await start(tester);
      await tap(tester, find.byType(PocketButton));
      await tap(tester, inPanel('All occasions'));
      expect(find.byType(OccasionsScreen), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('the panel fits a short screen: it scrolls', (tester) async {
      final (db, _) = await start(tester, height: 520);
      await tap(tester, find.byType(PocketButton));
      final panel = tester.getRect(find.byType(PocketSwitchPanel));
      expect(panel.bottom, lessThanOrEqualTo(520 - 16));
      await tester.ensureVisible(inPanel('All occasions'));
      await settle(tester);
      await tap(tester, inPanel('All occasions'));
      expect(find.byType(OccasionsScreen), findsOneWidget);
      await closeApp(tester, db);
    });
  });

  group("a group's page", () {
    // The ids fillSampleOccasions gives the groups.
    const tour = 1;
    const gifts = 2;

    testWidgets('the open ones, then the finished ones; a row opens one', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasionGroup(tour), height: 1000);
      expect(find.text('Tour'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('12,400 so far'), findsOneWidget);
      expect(find.text('Finished'), findsOneWidget);
      expect(find.text('8,650 in all'), findsOneWidget);
      // The card already says open: the row says only when.
      expect(find.text('Oct 16 to 18'), findsOneWidget);
      expect(find.text('Mar 2026 · 9 expenses'), findsOneWidget);
      expect(tester.getTopLeft(find.text("Cox's Bazar")).dy, lessThan(tester.getTopLeft(find.text('Sajek Valley')).dy));
      // Only this group's.
      expect(find.text("Niece's wedding"), findsNothing);
      await tap(tester, find.text('Sajek Valley'));
      expect(find.byType(OccasionScreen), findsOneWidget);
      expect(find.text('Finished · Mar 2026 · 9 expenses'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('with none open there is no Open card', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasionGroup(gifts), open: false);
      expect(find.text('Gifts'), findsOneWidget);
      expect(find.text('Open'), findsNothing);
      expect(find.text('Finished'), findsOneWidget);
      expect(find.text("Colleague's birthday"), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('New occasion starts one in this group', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasionGroup(gifts));
      await tap(tester, find.text('New occasion'));
      expect(find.byType(OccasionFormScreen), findsOneWidget);
      // The newest occasion is a Tour, but this one starts in Gifts.
      expect(chosen(tester, 'Gifts'), isTrue);
      expect(chosen(tester, 'Tour'), isFalse);
      await closeApp(tester, db);
    });

    testWidgets('Back goes where it came from', (tester) async {
      final (db, _) = await start(tester);
      await tap(tester, find.byType(PocketButton));
      await tap(tester, inPanel('Tour'));
      expect(find.byType(OccasionGroupScreen), findsOneWidget);
      await tap(tester, find.bySemanticsLabel('Back'));
      expect(find.byType(HomeScreen), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('one that does not exist says so', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasionGroup(99));
      expect(find.text('Group not found'), findsOneWidget);
      await closeApp(tester, db);
    });
  });

  group('the page of an occasion', () {
    testWidgets('what it cost, by category and day by day', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasion(cox), height: 1400);
      expect(find.text("Cox's Bazar"), findsOneWidget);
      expect(find.text('Tour'), findsOneWidget);
      expect(find.text('Spent so far'), findsOneWidget);
      expect(find.text('12,400'), findsOneWidget);
      expect(find.text('Open · Oct 16 to 18 · 5 expenses'), findsOneWidget);
      expect(find.text('By category'), findsOneWidget);
      expect(find.text('5 categories'), findsOneWidget);
      // The biggest first, each with its share of the total.
      final card = find.ancestor(of: find.text('By category'), matching: find.byType(BandCard));
      Finder inCard(String text) => find.descendant(of: card, matching: find.text(text));
      final order = ['Miscellaneous', 'Transportation', 'Snacks', 'Gifts', 'Shopping'];
      for (var i = 1; i < order.length; i++) {
        expect(
          tester.getTopLeft(inCard(order[i - 1])).dy,
          lessThan(tester.getTopLeft(inCard(order[i])).dy),
          reason: '${order[i - 1]} is above ${order[i]}',
        );
      }
      for (final share in ['43.5%', '24.2%', '14.9%', '9.7%', '7.7%']) {
        expect(inCard(share), findsOneWidget);
      }
      // The days, the newest first, with the same rows as Home.
      expect(find.text('Seafood dinner'), findsOneWidget);
      expect(find.text('Hotel, 2 nights'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Add expense'), findsOneWidget);
      expect(find.text('Finish'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('a row opens its details; holding it offers Edit and Delete', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasion(cox), height: 1400);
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

    testWidgets('Add expense adds into it', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasion(cox));
      await tap(tester, find.text('Add expense'));
      expect(find.byType(AddScreen), findsOneWidget);
      await tap(tester, find.text('Snacks'));
      await keys(tester, '250');
      await tap(tester, find.text('Save'));
      hideToast();
      await settleFor(tester, rounds: 3);
      expect(find.byType(OccasionScreen), findsOneWidget);
      expect(find.text('12,650'), findsOneWidget);
      expect(find.text('Open · Oct 16 to 18 · 6 expenses'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('Finish asks first; a finished occasion leaves Home', (tester) async {
      final (db, _) = await start(tester);
      await tap(tester, find.text("Cox's Bazar"));
      await tap(tester, find.text('Finish'));
      expect(find.text("Finish Cox's Bazar?"), findsOneWidget);
      expect(find.text('It leaves Home and Add expense.'), findsOneWidget);
      expect(find.text('Its expenses stay. You can open it again any time.'), findsOneWidget);
      await tap(tester, find.text('Not yet'));
      expect(find.text('Spent so far'), findsOneWidget);

      await tap(tester, find.text('Finish'));
      await tap(tester, find.text('Finish').last);
      await settleFor(tester, rounds: 3);
      expect(find.text("Cox's Bazar is finished"), findsOneWidget);
      hideToast();
      await settle(tester);
      // It stays on its page, now finished.
      expect(find.text('Spent on this occasion'), findsOneWidget);
      expect(find.text('Finished · Oct 16 to 18 · 5 expenses'), findsOneWidget);
      expect(find.text('Open again'), findsOneWidget);
      expect(find.text('Add expense'), findsNothing);
      expect(find.text('Seafood dinner'), findsOneWidget);

      await tap(tester, find.bySemanticsLabel('Back'));
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('1 open'), findsOneWidget);
      expect(find.text("Cox's Bazar"), findsNothing);
      // And Add expense no longer offers it.
      await tap(tester, find.bySemanticsLabel('Add expense'));
      await tap(tester, find.bySemanticsLabel(RegExp('This expense will be saved in the pocket Personal')));
      expect(find.text("Niece's wedding"), findsOneWidget);
      expect(find.text("Cox's Bazar"), findsNothing);
      await closeApp(tester, db);
    });

    testWidgets('Open again brings a finished one back', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasion(sajek));
      expect(find.text('Spent on this occasion'), findsOneWidget);
      expect(find.text('8,650'), findsOneWidget);
      expect(find.text('Finished · Mar 2026 · 9 expenses'), findsOneWidget);
      await tap(tester, find.text('Open again'));
      await settleFor(tester, rounds: 3);
      expect(find.text('Sajek Valley is open again'), findsOneWidget);
      hideToast();
      await settle(tester);
      expect(find.text('Spent so far'), findsOneWidget);
      expect(find.text('Open · Mar 2026 · 9 expenses'), findsOneWidget);
      expect(find.text('Add expense'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('one that does not exist says so', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasion(999));
      expect(find.text('Occasion not found'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('a pocket is not an occasion', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasion(1));
      expect(find.text('Occasion not found'), findsOneWidget);
      await closeApp(tester, db);
    });
  });

  group('new and edit', () {
    testWidgets('a first occasion: starter groups, and Save opens its page', (tester) async {
      final (db, _) = await start(tester, occasions: false);
      await tap(tester, find.byType(PocketButton));
      await tap(tester, inPanel('New occasion'));
      expect(find.text('New occasion'), findsOneWidget);
      expect(find.text('Tour'), findsOneWidget);
      expect(find.text('Gifts'), findsOneWidget);
      expect(find.text('New group'), findsOneWidget);
      expect(chosen(tester, 'Tour'), isTrue);
      // Nothing to save without a name.
      await tap(tester, find.text('Save'));
      expect(find.byType(OccasionFormScreen), findsOneWidget);

      await tester.enterText(find.byType(EditableText).first, 'Sylhet trip');
      await settle(tester);
      await tap(tester, find.text('Gifts'));
      expect(chosen(tester, 'Gifts'), isTrue);
      expect(chosen(tester, 'Tour'), isFalse);
      await tap(tester, find.text('Save'));
      await settleFor(tester, rounds: 3);
      // Its own page, in place of the form.
      expect(find.byType(OccasionFormScreen), findsNothing);
      expect(find.byType(OccasionScreen), findsOneWidget);
      expect(find.text('Sylhet trip'), findsOneWidget);
      expect(find.text('Gifts'), findsOneWidget);
      expect(find.text('Open · started today'), findsOneWidget);
      expect(find.text('Nothing here yet'), findsOneWidget);
      expect(find.textContaining('Tap Add expense'), findsOneWidget);

      await tap(tester, find.bySemanticsLabel('Back'));
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('1 open'), findsOneWidget);
      expect(find.text('Gifts · nothing spent yet'), findsOneWidget);
      // Only the group that was used is kept.
      final groups = await tester.runAsync(() => OccasionsRepo(db, pockets: PocketsRepo(db)).groups());
      expect(groups!.map((g) => g.name), ['Gifts']);
      await closeApp(tester, db);
    });

    testWidgets('a new group is typed in the form', (tester) async {
      final (db, _) = await start(tester, location: Routes.newOccasion);
      // The group of the newest occasion is the one chosen.
      expect(chosen(tester, 'Tour'), isTrue);
      await tester.enterText(find.byType(EditableText).first, 'Eid shopping');
      await settle(tester);
      await tap(tester, find.text('New group'));
      expect(chosen(tester, 'New group'), isTrue);
      expect(chosen(tester, 'Tour'), isFalse);
      expect(find.text('Group name, like Tour'), findsOneWidget);
      // No group yet: nothing to save.
      await tap(tester, find.text('Save'));
      expect(find.byType(OccasionFormScreen), findsOneWidget);
      await tester.enterText(find.byType(EditableText).at(1), 'Festival');
      await settle(tester);
      await tap(tester, find.text('Save'));
      await settleFor(tester, rounds: 3);
      expect(find.byType(OccasionScreen), findsOneWidget);
      expect(find.text('Eid shopping'), findsOneWidget);
      expect(find.text('Festival'), findsOneWidget);
      final groups = await tester.runAsync(() => OccasionsRepo(db, pockets: PocketsRepo(db)).groups());
      expect(groups!.map((g) => g.name), ['Tour', 'Gifts', 'Festival']);
      await closeApp(tester, db);
    });

    testWidgets('typing the name of a group that exists uses that group', (tester) async {
      final (db, _) = await start(tester, location: Routes.newOccasion);
      await tester.enterText(find.byType(EditableText).first, 'Eid gifts');
      await settle(tester);
      await tap(tester, find.text('New group'));
      await tester.enterText(find.byType(EditableText).at(1), 'gifts');
      await settle(tester);
      await tap(tester, find.text('Save'));
      await settleFor(tester, rounds: 3);
      expect(find.byType(OccasionScreen), findsOneWidget);
      final groups = await tester.runAsync(() => OccasionsRepo(db, pockets: PocketsRepo(db)).groups());
      expect(groups!.map((g) => g.name), ['Tour', 'Gifts']);
      await closeApp(tester, db);
    });

    testWidgets('two occasions cannot share a name', (tester) async {
      final (db, _) = await start(tester, location: Routes.newOccasion);
      await tester.enterText(find.byType(EditableText).first, "cox's bazar");
      await settle(tester);
      await tap(tester, find.text('Save'));
      await settleFor(tester, rounds: 3);
      expect(find.text("You already have an occasion called cox's bazar"), findsOneWidget);
      expect(find.byType(OccasionFormScreen), findsOneWidget);
      hideToast();
      await closeApp(tester, db);
    });

    testWidgets('Edit renames it and moves it to another group', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasion(cox));
      await tap(tester, find.bySemanticsLabel('Edit occasion'));
      expect(find.text('Edit occasion'), findsOneWidget);
      expect(find.text("Cox's Bazar"), findsWidgets);
      expect(chosen(tester, 'Tour'), isTrue);
      await tester.enterText(find.byType(EditableText).first, 'Beach trip');
      await settle(tester);
      await tap(tester, find.text('Gifts'));
      await tap(tester, find.text('Save'));
      await settleFor(tester, rounds: 3);
      expect(find.byType(OccasionFormScreen), findsNothing);
      expect(find.byType(OccasionScreen), findsOneWidget);
      expect(find.text('Beach trip'), findsOneWidget);
      expect(find.descendant(of: find.byType(SubHeader), matching: find.text('Gifts')), findsOneWidget);
      expect(find.text('12,400'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('Delete occasion asks, deletes its expenses, and goes back to Home', (tester) async {
      final (db, ids) = await start(tester);
      await tap(tester, find.text("Cox's Bazar"));
      await tap(tester, find.bySemanticsLabel('Edit occasion'));
      await tester.ensureVisible(find.text('Delete occasion'));
      await settle(tester);
      await tap(tester, find.text('Delete occasion'));
      expect(find.text("Delete Cox's Bazar?"), findsOneWidget);
      expect(find.text('Also deletes 5 expenses and photos'), findsOneWidget);
      // Locked until the box is ticked.
      await tap(tester, find.text('Delete occasion').last);
      expect(find.text("Delete Cox's Bazar?"), findsOneWidget);
      await tap(tester, find.text('Yes, delete 5 expenses'));
      await tap(tester, find.text('Delete occasion').last);
      await settleFor(tester, rounds: 4);
      expect(find.text("Cox's Bazar deleted"), findsOneWidget);
      hideToast();
      await settle(tester);
      expect(find.byType(OccasionFormScreen), findsNothing);
      expect(find.byType(OccasionScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('1 open'), findsOneWidget);
      expect(await tester.runAsync(() => ExpensesRepo(db).count(ids.cox)), 0);
      expect(find.text('34,555'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('an empty occasion is deleted without the tick', (tester) async {
      final db = await sampleDatabase(tester);
      final id = await tester.runAsync(() async {
        final repo = OccasionsRepo(db, pockets: PocketsRepo(db), clock: Clock.fixed(mockupNow));
        return repo.add(name: 'Picnic', emoji: '🎉', groupId: await repo.groupNamed('Tour'));
      });
      await pumpApp(tester, db: db, location: Routes.editOccasion(id!));
      await tester.ensureVisible(find.text('Delete occasion'));
      await settle(tester);
      await tap(tester, find.text('Delete occasion'));
      expect(find.text('This occasion is empty.'), findsOneWidget);
      expect(find.textContaining('Yes, delete'), findsNothing);
      await tap(tester, find.text('Delete occasion').last);
      await settleFor(tester, rounds: 4);
      hideToast();
      await settle(tester);
      final left = await tester.runAsync(() => OccasionsRepo(db, pockets: PocketsRepo(db)).all());
      expect(left, isEmpty);
      await closeApp(tester, db);
    });
    testWidgets("deleting a group's last occasion does not land on the group's empty page", (tester) async {
      // Review of 2026-12-03: it went back to "Group not found".
      final db = await sampleDatabase(tester);
      final group = await tester.runAsync(() async {
        final repo = OccasionsRepo(db, pockets: PocketsRepo(db), clock: Clock.fixed(mockupNow));
        return repo.groupNamed('Family');
      });
      await tester.runAsync(() async {
        final repo = OccasionsRepo(db, pockets: PocketsRepo(db), clock: Clock.fixed(mockupNow));
        await repo.add(name: 'Picnic', emoji: '🎉', groupId: group!);
      });
      await pumpApp(tester, db: db);
      await pushRoute(tester, Routes.occasionGroup(group!));
      await tap(tester, find.text('Picnic'));
      await tap(tester, find.bySemanticsLabel('Edit occasion'));
      await tester.ensureVisible(find.text('Delete occasion'));
      await settle(tester);
      await tap(tester, find.text('Delete occasion'));
      await tap(tester, find.text('Delete occasion').last);
      await settleFor(tester, rounds: 4);
      expect(find.text('Picnic deleted'), findsOneWidget);
      hideToast();
      await settle(tester);
      expect(find.text('Group not found'), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      await closeApp(tester, db);
    });
  });

  group('all occasions', () {
    testWidgets('group by group, the open ones first', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasions);
      expect(find.text('Occasions'), findsOneWidget);
      expect(find.text('Tour'), findsOneWidget);
      expect(find.text('21,050 in all'), findsOneWidget);
      expect(find.text('Gifts'), findsOneWidget);
      expect(find.text('6,500 in all'), findsOneWidget);
      expect(find.text('Open · Oct 16 to 18'), findsOneWidget);
      expect(find.text('12,400'), findsOneWidget);
      expect(find.text('Mar 2026 · 9 expenses'), findsOneWidget);
      expect(find.text('8,650'), findsOneWidget);
      expect(find.text('Open · Since Oct 10'), findsOneWidget);
      expect(find.text('Aug 2026 · 1 expense'), findsOneWidget);
      expect(tester.getTopLeft(find.text("Cox's Bazar")).dy, lessThan(tester.getTopLeft(find.text('Sajek Valley')).dy));
      expect(find.text('How occasions work'), findsOneWidget);
      await tap(tester, find.text('Sajek Valley'));
      expect(find.byType(OccasionScreen), findsOneWidget);
      expect(find.text('Finished · Mar 2026 · 9 expenses'), findsOneWidget);
      await closeApp(tester, db);
    });

    testWidgets('none yet: says so, and New occasion opens the form', (tester) async {
      final (db, _) = await start(tester, location: Routes.occasions, occasions: false);
      expect(find.text('No occasions yet'), findsOneWidget);
      expect(find.text('How occasions work'), findsOneWidget);
      await tap(tester, find.text('New occasion'));
      expect(find.byType(OccasionFormScreen), findsOneWidget);
      await closeApp(tester, db);
    });
  });

  group('Add expense', () {
    testWidgets('"Save in" lists the pockets and the open occasions', (tester) async {
      final (db, ids) = await start(tester);
      await tap(tester, find.bySemanticsLabel('Add expense'));
      await tap(tester, find.bySemanticsLabel(RegExp('This expense will be saved in the pocket Personal')));
      expect(find.text('Save in'), findsOneWidget);
      expect(find.text('Pockets'), findsOneWidget);
      expect(find.text('Occasions'), findsWidgets);
      expect(find.text('Sajek Valley'), findsNothing);
      await tap(tester, find.text("Niece's wedding"));
      expect(
        find.bySemanticsLabel(RegExp("This expense will be saved in the occasion Niece's wedding")),
        findsOneWidget,
      );
      await tap(tester, find.text('Gifts'));
      await keys(tester, '900');
      await tap(tester, find.text('Save'));
      hideToast();
      await settleFor(tester, rounds: 3);
      expect(await tester.runAsync(() => ExpensesRepo(db).count(ids.wedding)), 3);
      expect(find.text('Gifts · 5,900 so far'), findsOneWidget);
      expect(find.text('34,555'), findsOneWidget);
      await closeApp(tester, db);
    });
  });
}
