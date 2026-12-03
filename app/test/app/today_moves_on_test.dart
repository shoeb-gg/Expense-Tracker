import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/features/add/add_events.dart';
import 'package:spill_the_bills/features/home/home_state.dart';
import 'package:spill_the_bills/state/providers.dart';

import '../support/add_support.dart';
import '../support/shots.dart';

/// A clock the test moves by hand; it ticks like the phone's.
class _MovingClock extends Clock {
  _MovingClock(this.time);

  DateTime time;

  @override
  DateTime now() => time;
}

/// "Today" moves on while the app stays open: at midnight, and when the
/// app comes back to the screen on a later day (Android keeps an app alive
/// for days).
void main() {
  setUpAll(loadShotFonts);

  Future<void> backToScreen(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
  }

  testWidgets('back on the screen the next morning: Home is on the new month', (tester) async {
    final clock = _MovingClock(DateTime(2026, 10, 31, 23, 58));
    final db = await sampleDatabase(tester);
    await pumpApp(tester, db: db, clock: clock);
    expect(find.text('Spent in October'), findsOneWidget);

    clock.time = DateTime(2026, 11, 1, 8);
    await backToScreen(tester);
    expect(appContainer(tester).read(todayProvider), dayOf(2026, 11, 1));
    expect(find.text('Spent in November'), findsOneWidget);
    await closeApp(tester, db);
  });

  testWidgets('open at midnight: today moves on by itself', (tester) async {
    final clock = _MovingClock(DateTime(2026, 10, 31, 23, 59, 30));
    final db = await sampleDatabase(tester);
    await pumpApp(tester, db: db, clock: clock);
    expect(appContainer(tester).read(todayProvider), dayOf(2026, 10, 31));

    clock.time = DateTime(2026, 11, 1, 0, 0, 5);
    await tester.pump(const Duration(seconds: 40));
    await settle(tester);
    expect(appContainer(tester).read(todayProvider), dayOf(2026, 11, 1));
    expect(find.text('Spent in November'), findsOneWidget);

    // And again the night after.
    clock.time = DateTime(2026, 11, 2, 0, 0, 5);
    await tester.pump(const Duration(days: 1));
    await settle(tester);
    expect(appContainer(tester).read(todayProvider), dayOf(2026, 11, 2));
    await closeApp(tester, db);
  });

  testWidgets('Home swiped back to this month follows the clock again', (tester) async {
    final clock = _MovingClock(DateTime(2026, 10, 31, 23, 58));
    final db = await sampleDatabase(tester);
    await pumpApp(tester, db: db, clock: clock);
    final home = appContainer(tester).read(homeMonthProvider.notifier);
    home.show((year: 2026, month: 9));
    home.show((year: 2026, month: 10));
    expect(appContainer(tester).read(homeMonthProvider), isNull, reason: 'this month: follow the clock');
    home.showDay(dayOf(2026, 10, 5));
    expect(appContainer(tester).read(homeMonthProvider), isNull);

    clock.time = DateTime(2026, 11, 1, 8);
    await backToScreen(tester);
    expect(find.text('Spent in November'), findsOneWidget);
    await closeApp(tester, db);
  });

  testWidgets('saving the same expense again brings Home to its month again', (tester) async {
    final db = await sampleDatabase(tester);
    await pumpApp(tester, db: db);
    final container = appContainer(tester);
    final saved = (id: 8, pocketId: 1, day: dayOf(2026, 9, 12));
    container.read(lastSavedExpenseProvider.notifier).saved(saved);
    expect(container.read(homeMonthProvider), (year: 2026, month: 9));
    container.read(homeMonthProvider.notifier).show((year: 2026, month: 5));
    container.read(lastSavedExpenseProvider.notifier).saved(saved);
    expect(container.read(homeMonthProvider), (year: 2026, month: 9));
    await closeApp(tester, db);
  });
}
