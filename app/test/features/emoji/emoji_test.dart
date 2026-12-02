import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/data/categories_repo.dart';
import 'package:spill_the_bills/features/categories/category_parts.dart';
import 'package:spill_the_bills/features/emoji/all_emojis_screen.dart';
import 'package:spill_the_bills/features/emoji/emoji_card.dart';
import 'package:spill_the_bills/features/emoji/emoji_library.dart';
import 'package:spill_the_bills/features/pockets/pocket_emojis.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/widgets/kit.dart';

import '../../support/board.dart';
import '../../support/emoji.dart';
import '../../support/shots.dart';
import '../../support/test_db.dart';

/// The emojis of the picker's cells on screen, in reading order.
List<String> _cells(WidgetTester tester) => [
  for (final cell in tester.widgetList<EmojiCell>(
    find.descendant(of: find.byType(EmojiCard), matching: find.byType(EmojiCell)),
  ))
    cell.emoji,
];

String? _ringed(WidgetTester tester) {
  for (final cell in tester.widgetList<EmojiCell>(find.byType(EmojiCell))) {
    if (cell.selected) return cell.emoji;
  }
  return null;
}

void main() {
  setUpAll(loadShotFonts);

  group('the built-in library', () {
    final all = [for (final g in emojiLibrary) ...g.emojis];
    final known = {
      for (final s in allEmojiSections)
        for (final e in s.emojis) e.emoji,
    };

    test('nine groups of 18: four and a half times the old 36', () {
      expect(emojiLibrary.map((g) => g.title), [
        'Food', 'Home', 'Travel', 'Shopping', 'Health', 'Fun', 'Events', 'Money', 'Other', //
      ]);
      expect(emojiLibrary.every((g) => g.emojis.length == 18), isTrue);
      expect(all.length, 162);
    });

    test('no emoji twice, and every one is a real emoji', () {
      expect(all.toSet().length, all.length);
      expect(all.where((e) => !known.contains(e)), isEmpty);
    });

    test('what categories and pockets start with is in it', () async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final seeded = [for (final c in await CategoriesRepo(db).all()) c.emoji];
      for (final e in [...seeded, ...pocketStartEmojis, newCategoryEmoji]) {
        expect(libraryGroupOf(e), isNotNull, reason: e);
      }
      expect(libraryGroupOf('\u{1F984}'), isNull);
      expect(libraryGroupNamed('Events'), 6);
      expect(libraryGroupNamed('Nope'), isNull);
    });
  });

  group('the search of all emojis', () {
    List<String> found(String q) => [for (final e in searchEmojis(q)) e.emoji];

    test('the full list is the usual keyboard list', () {
      expect(allEmojiSections.map((s) => s.title), [
        'Smileys', 'People', 'Animals and nature', 'Food and drink', 'Travel and places', //
        'Activities', 'Objects', 'Symbols', 'Flags',
      ]);
      final count = allEmojiSections.fold<int>(0, (n, s) => n + s.emojis.length);
      expect(count, greaterThan(1800));
    });

    test('by a word of the name; whole-word starts come first', () {
      final cakes = found('cake');
      expect(cakes, containsAll(['\u{1F382}', '\u{1F370}', '\u{1F96E}', '\u{1F9C1}']));
      // "birthday cake" has the word; "cupcake" only holds it.
      expect(cakes.indexOf('\u{1F382}'), lessThan(cakes.indexOf('\u{1F9C1}')));
      expect(found('unicorn'), ['\u{1F984}']);
      expect(found('Bangladesh'), ['\u{1F1E7}\u{1F1E9}']);
      expect(found('bus'), contains('\u{1F68C}'));
    });

    test('several words must all be found, in any order', () {
      expect(found('red car'), contains('\u{1F697}'));
      expect(found('car red'), found('red car'));
      expect(found('cake zebra'), isEmpty);
    });

    test('nothing typed, or nothing known: no result', () {
      expect(found(''), isEmpty);
      expect(found('   '), isEmpty);
      expect(found('qqqq'), isEmpty);
    });
  });

  group('the Emoji card', () {
    testWidgets('a new category opens on Food; a tab shows its 18', (tester) async {
      final db = openTestDatabase();
      await pumpApp(tester, db: db, location: Routes.newCategory);
      await boardHeight(tester, 1300);
      expect(_cells(tester), emojiLibrary[0].emojis);
      expect(find.text('Pick any emoji from your keyboard'), findsNothing);

      await tapEmojiTab(tester, 'Health');
      expect(_cells(tester), emojiLibrary[4].emojis);
      await tester.tap(find.bySemanticsLabel('\u{1F9B7}'));
      await settle(tester);
      expect(_ringed(tester), '\u{1F9B7}');
      // The preview tile at the top shows it too.
      expect(find.text('\u{1F9B7}'), findsNWidgets(2));
      await closeApp(tester, db);
    });

    testWidgets('editing opens on the group of its emoji, ringed', (tester) async {
      final db = openTestDatabase();
      final gym = (await tester.runAsync(() => CategoriesRepo(db).findByName('Gym')))!;
      await pumpApp(tester, db: db, location: Routes.editCategory(gym.id));
      await boardHeight(tester, 1300);
      expect(_cells(tester), emojiLibrary[4].emojis);
      expect(_ringed(tester), gym.emoji);
      await closeApp(tester, db);
    });

    testWidgets('showing the open tab moves the row of tabs only: the form opens at its top', (tester) async {
      final db = openTestDatabase();
      final gym = (await tester.runAsync(() => CategoriesRepo(db).findByName('Gym')))!;
      // A phone's height: the form is longer than the screen, so it scrolls.
      await pumpApp(tester, db: db, location: Routes.editCategory(gym.id));
      final page = tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(page.position.axis, Axis.vertical);
      expect(page.position.maxScrollExtent, greaterThan(0));
      expect(page.position.pixels, 0);
      // Its tab, a late one, is in view all the same.
      final tab = tester.getRect(find.descendant(of: find.byType(EmojiCard), matching: find.text('Health')));
      expect(tab.left, greaterThanOrEqualTo(16));
      expect(tab.right, lessThanOrEqualTo(360 - 16));
      await closeApp(tester, db);
    });

    testWidgets('a new pocket opens on Money, where its emoji is', (tester) async {
      final db = openTestDatabase();
      await pumpApp(tester, db: db, location: Routes.newPocket);
      expect(_cells(tester), emojiLibrary[7].emojis);
      // Personal has the purse; the next free one is the money bag.
      expect(_ringed(tester), '\u{1F4B0}');
      await closeApp(tester, db);
    });

    testWidgets('Search all emojis: find one by name and it is chosen', (tester) async {
      final db = openTestDatabase();
      await pumpApp(tester, db: db, location: Routes.newCategory);
      await boardHeight(tester, 1300);
      await tester.enterText(find.byType(TextField).first, 'Pets');
      await settle(tester);
      await tester.tap(find.text('Search all emojis'));
      await settle(tester);
      expect(find.byType(AllEmojisScreen), findsOneWidget);
      expect(find.text('Smileys'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'unicorn');
      await settle(tester);
      expect(find.text('Smileys'), findsNothing);
      expect(tester.widgetList<EmojiCell>(find.byType(EmojiCell)).map((c) => c.emoji), ['\u{1F984}']);
      expect(find.bySemanticsLabel(RegExp('^unicorn')), findsOneWidget, reason: 'read out by its name');
      await tester.tap(find.byType(EmojiCell));
      await settle(tester);

      expect(find.byType(AllEmojisScreen), findsNothing);
      expect(find.text('\u{1F984}'), findsOneWidget, reason: 'on the preview tile');
      expect(_ringed(tester), isNull, reason: 'not one of the library');
      await tester.tap(find.widgetWithText(Pill, 'Save'));
      await settleFor(tester);
      final saved = await tester.runAsync(() => CategoriesRepo(db).findByName('Pets'));
      expect(saved!.emoji, '\u{1F984}');
      await closeApp(tester, db);
    });

    testWidgets('an emoji of the library found by search shows its tab', (tester) async {
      final db = openTestDatabase();
      await pumpApp(tester, db: db, location: Routes.newPocket);
      await tester.tap(find.text('Search all emojis'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'tooth');
      await settle(tester);
      await tester.tap(find.byType(EmojiCell).first);
      await settle(tester);
      expect(_cells(tester), emojiLibrary[4].emojis);
      expect(_ringed(tester), '\u{1F9B7}');
      await closeApp(tester, db);
    });

    testWidgets('a word nobody knows; Back picks nothing', (tester) async {
      final db = openTestDatabase();
      await pumpApp(tester, db: db, location: Routes.newPocket);
      await tester.tap(find.text('Search all emojis'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'qqqq');
      await settle(tester);
      expect(find.text('No emoji found'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Clear the search'));
      await settle(tester);
      expect(find.text('Smileys'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byType(AllEmojisScreen), findsNothing);
      expect(_ringed(tester), '\u{1F4B0}', reason: 'unchanged');
      await closeApp(tester, db);
    });
  });

  testWidgets('pictures of the emoji card and the search', (tester) async {
    final db = openTestDatabase();
    await pumpApp(tester, db: db, location: Routes.newPocket);
    await takeShot(tester, 'emoji_card_pocket');
    await tester.tap(find.text('Search all emojis'));
    await settle(tester);
    await takeShot(tester, 'emoji_all');
    await tester.enterText(find.byType(TextField), 'cake');
    await settle(tester);
    await takeShot(tester, 'emoji_search');
    await closeApp(tester, db);
    final db2 = openTestDatabase();
    await pumpApp(tester, db: db2, location: Routes.newCategory);
    await boardHeight(tester, 1250);
    await takeShot(tester, 'emoji_card_category');
    await closeApp(tester, db2);
  });
}
