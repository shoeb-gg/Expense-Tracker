/// Pictures of Occasions as built: Home's card, the pocket panel, a group's
/// page, an occasion's page, the list and the form. Compare with the approved design
/// in `occasions_mock_shots_test.dart`.
@Tags(['shots'])
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/data/occasions_repo.dart';
import 'package:spill_the_bills/data/pockets_repo.dart';
import 'package:spill_the_bills/features/home/pocket_button.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/state/settings.dart';
import 'package:spill_the_bills/theme/tokens.dart';

import '../support/board.dart';
import '../support/occasion_samples.dart';
import '../support/shots.dart';

void main() {
  setUpAll(loadShotFonts);

  // The ids fillSampleOccasions gives (Personal is 1).
  const sajek = 2;
  const cox = 5;

  Future<AppDatabase> open(
    WidgetTester tester, {
    String location = Routes.home,
    bool occasions = true,
    AppSettings settings = const AppSettings(),
    double height = 780,
  }) async {
    final db = await sampleDatabase(tester);
    if (occasions) await tester.runAsync(() => fillSampleOccasions(db));
    await pumpApp(tester, db: db, location: location, settings: settings);
    await boardHeight(tester, height);
    return db;
  }

  testWidgets('Home while occasions are open', (tester) async {
    final db = await open(tester);
    await takeShot(tester, 'occasion_home');
    await closeApp(tester, db);
  });

  testWidgets('Home, light Coral', (tester) async {
    final db = await open(
      tester,
      settings: const AppSettings(mood: Mood.coral, themeMode: AppThemeMode.light),
    );
    await takeShot(tester, 'occasion_home_light');
    await closeApp(tester, db);
  });

  testWidgets('the pocket button, before any occasion', (tester) async {
    final db = await open(tester, occasions: false);
    await tester.tap(find.byType(PocketButton));
    await takeShot(tester, 'occasion_start');
    await closeApp(tester, db);
  });

  testWidgets('the pocket button lists the groups with an open occasion', (tester) async {
    final db = await open(tester);
    await tester.tap(find.byType(PocketButton));
    await takeShot(tester, 'occasion_switch');
    await closeApp(tester, db);
  });

  testWidgets("a group's page: open, then finished", (tester) async {
    final db = await open(tester, location: Routes.occasionGroup(1));
    await takeShot(tester, 'occasion_group');
    await closeApp(tester, db);
  });

  testWidgets('a new occasion, nothing spent yet', (tester) async {
    final db = await sampleDatabase(tester);
    final id = await tester.runAsync(() async {
      final repo = OccasionsRepo(db, pockets: PocketsRepo(db), clock: Clock.fixed(mockupNow));
      return repo.add(name: "Cox's Bazar", emoji: '🏖️', groupId: await repo.groupNamed('Tour'));
    });
    await pumpApp(tester, db: db, location: Routes.occasion(id!));
    await takeShot(tester, 'occasion_new_page');
    await closeApp(tester, db);
  });

  testWidgets('the page of one occasion', (tester) async {
    final db = await open(tester, location: Routes.occasion(cox), height: 1370);
    await takeShot(tester, 'occasion_page');
    await tester.tap(find.text('Finish'));
    await takeShot(tester, 'occasion_finish_ask');
    await closeApp(tester, db);
  });

  testWidgets('the page at phone height', (tester) async {
    final db = await open(tester, location: Routes.occasion(cox));
    await takeShot(tester, 'occasion_page_phone');
    await closeApp(tester, db);
  });

  testWidgets('a finished occasion', (tester) async {
    final db = await open(tester, location: Routes.occasion(sajek), height: 1370);
    await takeShot(tester, 'occasion_finished');
    await closeApp(tester, db);
  });

  testWidgets('all occasions', (tester) async {
    final db = await open(tester, location: Routes.occasions);
    await takeShot(tester, 'occasion_list');
    await closeApp(tester, db);
  });

  testWidgets('all occasions, none yet', (tester) async {
    final db = await open(tester, location: Routes.occasions, occasions: false);
    await takeShot(tester, 'occasion_list_empty');
    await closeApp(tester, db);
  });

  testWidgets('new occasion, and a new group', (tester) async {
    final db = await open(tester, location: Routes.newOccasion, occasions: false, height: 900);
    await tester.enterText(find.byType(EditableText).first, "Cox's Bazar");
    await takeShot(tester, 'occasion_form');
    await tester.tap(find.text('New group'));
    await settle(tester);
    await tester.enterText(find.byType(EditableText).at(1), 'Wedding');
    await takeShot(tester, 'occasion_form_new_group');
    await closeApp(tester, db);
  });

  testWidgets('edit occasion', (tester) async {
    final db = await open(tester, location: Routes.editOccasion(cox), height: 900);
    await takeShot(tester, 'occasion_edit');
    await closeApp(tester, db);
  });
}
