import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/widgets/app_shell.dart';

/// A tab label in the bottom bar (the plus button covers the bar's centre,
/// so the bar itself is never "hit-testable" at its middle).
Finder barTab(String label) => find.descendant(of: find.byType(AppNavBar), matching: find.text(label));

/// Taps a tab of the bottom bar: "Home", "Insights", "Reminders", "Settings".
Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(barTab(label));
  await tester.pumpAndSettle();
}

/// Opens a screen behind the Insights tab: taps the tab, then [view] in its
/// menu ("Charts", "Reports", "All expenses").
Future<void> openInsights(WidgetTester tester, String view) async {
  await tapTab(tester, 'Insights');
  // The menu's row, not a title of the screen below it.
  await tester.tap(find.text(view).hitTestable().last);
  await tester.pumpAndSettle();
}
