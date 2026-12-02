import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/features/emoji/emoji_card.dart';

import 'shots.dart';

/// Taps a tab of the emoji card ("Events"), scrolling the row of tabs to it
/// first: the later ones start out of view.
Future<void> tapEmojiTab(WidgetTester tester, String label) async {
  final tab = find.descendant(of: find.byType(EmojiCard), matching: find.text(label));
  await tester.ensureVisible(tab);
  await settle(tester);
  await tester.tap(tab);
  await settle(tester);
}
