/// Pictures of All expenses as built. Compare with the approved design in
/// `all_expenses_mock_shots_test.dart`.
@Tags(['shots'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/state/settings.dart';
import 'package:spill_the_bills/theme/tokens.dart';

import '../support/board.dart';
import '../support/nav.dart';
import '../support/occasion_samples.dart';
import '../support/pocket_samples.dart' as samples;
import '../support/shots.dart';

void main() {
  setUpAll(loadShotFonts);

  Future<AppDatabase> open(
    WidgetTester tester, {
    String location = Routes.allExpenses,
    AppSettings settings = const AppSettings(),
    bool morePockets = false,
    double height = 780,
  }) async {
    final db = await sampleDatabase(tester);
    await tester.runAsync(() => fillSampleOccasions(db));
    if (morePockets) await tester.runAsync(() => samples.addMockupPockets(db));
    await pumpApp(tester, db: db, location: location, settings: settings);
    await boardHeight(tester, height);
    return db;
  }

  testWidgets('the Insights menu offers it', (tester) async {
    final db = await open(tester, location: Routes.home);
    await tapTab(tester, 'Insights');
    await takeShot(tester, 'all_menu');
    await closeApp(tester, db);
  });

  testWidgets('one month, everything', (tester) async {
    final db = await open(tester, height: 1320);
    await takeShot(tester, 'all_screen');
    await closeApp(tester, db);
  });

  testWidgets('at phone height', (tester) async {
    final db = await open(tester);
    await takeShot(tester, 'all_screen_phone');
    await closeApp(tester, db);
  });

  testWidgets('an earlier month, with This month', (tester) async {
    final db = await open(tester, height: 1000);
    await tester.tap(find.bySemanticsLabel('Previous month'));
    await settle(tester);
    await takeShot(tester, 'all_screen_past');
    await closeApp(tester, db);
  });

  testWidgets('light Iris', (tester) async {
    final db = await open(
      tester,
      settings: const AppSettings(mood: Mood.iris, themeMode: AppThemeMode.light),
      height: 1320,
    );
    await takeShot(tester, 'all_screen_light');
    await closeApp(tester, db);
  });

  testWidgets('several pockets: every row says where it belongs', (tester) async {
    final db = await open(tester, morePockets: true, height: 1320);
    await takeShot(tester, 'all_screen_pockets');
    await closeApp(tester, db);
  });

  testWidgets('a month with nothing', (tester) async {
    final db = await open(tester);
    await tester.tap(find.bySemanticsLabel('Next month'));
    await settle(tester);
    await takeShot(tester, 'all_screen_empty');
    await closeApp(tester, db);
  });

  testWidgets('holding a row of an occasion', (tester) async {
    final db = await open(tester, height: 1000);
    await tester.longPress(find.text('Shell crafts'));
    await settle(tester);
    await takeShot(tester, 'all_screen_hold');
    await tester.tapAt(const Offset(4, 4));
    await settle(tester);
    await closeApp(tester, db);
  });
}
