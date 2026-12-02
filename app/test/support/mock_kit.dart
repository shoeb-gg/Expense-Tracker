/// Helpers for design-review pictures of screens that are not built yet: the
/// mock screens are drawn with the app's real kit over the real app (theme,
/// fonts, sample data), so a picture shows what the built screen will look
/// like. Nothing here ships in the app.
///
/// The pictures are only written when the run names a folder:
///
/// ```
/// flutter test --dart-define=MOCK_SHOTS_DIR=<folder> test/shots/<name>_mock_shots_test.dart
/// ```
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/core/format.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/features/home/hero_card.dart';
import 'package:spill_the_bills/features/home/home_list.dart';
import 'package:spill_the_bills/features/home/home_state.dart';
import 'package:spill_the_bills/features/home/pocket_button.dart';
import 'package:spill_the_bills/state/providers.dart';
import 'package:spill_the_bills/theme/symbols.dart';
import 'package:spill_the_bills/theme/text.dart';
import 'package:spill_the_bills/theme/tokens.dart';
import 'package:spill_the_bills/widgets/kit.dart';

import 'shots.dart';

const String mockShotsDir = String.fromEnvironment('MOCK_SHOTS_DIR');
const bool mockShotsEnabled = mockShotsDir != '';

/// The family the icon package's own constants name
/// (`package:material_symbols_icons`).
const String _packageIconFamily = 'packages/material_symbols_icons/MaterialSymbolsRounded';
bool _iconsLoaded = false;

/// Loads the whole Material Symbols Rounded font from the icon package, so a
/// mock may use any `Symbols.<name>_rounded` of
/// `package:material_symbols_icons/symbols.dart` (the app's own copy of the
/// font holds only the icons the app uses). Call in `setUpAll` after
/// [loadShotFonts].
Future<void> loadMockIcons() async {
  if (_iconsLoaded) return;
  // Where pub put the package (tests run in the app folder).
  final config = jsonDecode(File(p.join('.dart_tool', 'package_config.json')).readAsStringSync()) as Map<String, dynamic>;
  final package = (config['packages'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .firstWhere((e) => e['name'] == 'material_symbols_icons');
  final root = Uri.parse(package['rootUri'] as String).toFilePath();
  final file = File(p.join(root, 'lib', 'fonts', 'MaterialSymbolsRounded.ttf'));
  final bytes = file.readAsBytesSync();
  final loader = FontLoader(_packageIconFamily)..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
  _iconsLoaded = true;
}

/// Shows [screen] over the pumped app, at once (no slide).
Future<void> pushMock(WidgetTester tester, Widget screen) async {
  final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    nav.push<void>(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => screen,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    ),
  );
  await settle(tester);
}

/// Writes the current frame to `<MOCK_SHOTS_DIR>/<name>.png` at 2x.
Future<void> saveBoard(WidgetTester tester, String name) async {
  await settle(tester);
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey<String>('shot-boundary')),
  );
  final file = File(p.join(mockShotsDir, '$name.png'));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    file
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}

/// The category named [name] (a default category of the sample data).
ExpenseCategory categoryNamed(WidgetRef ref, String name) =>
    ref.watch(categoriesProvider).value!.firstWhere((c) => c.name == name);

/// Home as it is, with [top] inserted above the day cards: the same header,
/// month card, day cards, bottom bar and plus button, built from the app's
/// own widgets over the sample data.
class MockHome extends ConsumerWidget {
  const MockHome({super.key, this.top = const []});

  final List<Widget> top;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final pocket = ref.watch(currentPocketProvider);
    final today = ref.watch(todayProvider);
    final month = yearMonthOfDay(today);
    final fmt = ref.watch(amountFormatProvider);
    final categories = ref.watch(categoriesByIdProvider);
    if (pocket == null) return const SizedBox.shrink();
    final expenses = ref
            .watch(
              expensesInRangeProvider((
                pocketId: pocket.id,
                from: monthStart(month.year, month.month),
                to: monthEnd(month.year, month.month),
              )),
            )
            .value ??
        const <Expense>[];
    return Scaffold(
      backgroundColor: c.bg,
      body: Stack(
        children: [
          Positioned.fill(
            bottom: kNavBarHeight,
            child: SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(
                    leading: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: PocketButton(pocket: pocket, onTap: () {}),
                    ),
                    actions: [
                      RoundIconButton(icon: Symbols.visibility_rounded, onTap: () {}),
                      RoundIconButton(icon: Symbols.calendar_month_rounded, onTap: () {}),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: HeroCard(
                      month: month,
                      caption: 'Spent in ${monthName(month.month)}',
                      value: fmt.format(totalOf(expenses)),
                      onMonthTap: () {},
                      onValueTap: () {},
                    ),
                  ),
                  Expanded(
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 24),
                        children: [
                          ...top,
                          for (final g in groupByDay(expenses))
                            DayCard(
                              group: g,
                              today: today,
                              format: fmt,
                              categories: categories,
                              onRow: (_, _, {required held}) {},
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: kNavBarHeight,
            child: AppNavBar(currentIndex: 0, onTap: (_) {}),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: kNavBarHeight - 42,
            child: Center(child: AddFab(onTap: () {})),
          ),
        ],
      ),
    );
  }
}

/// A list row like the app's own (Pockets, Categories): a 44 px tile, a
/// title over a quiet line, something at the right, and a hairline under the
/// text. [subtitle] is a widget so part of it can take a colour.
class MockRow extends StatelessWidget {
  const MockRow({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.divider = true,
    this.height = 68,
  });

  final Widget leading;
  final String title;
  final Widget subtitle;
  final Widget? trailing;
  final bool divider;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: height,
      child: Row(
        children: [
          const SizedBox(width: 16),
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              height: double.infinity,
              margin: const EdgeInsets.only(right: 16),
              foregroundDecoration: divider
                  ? BoxDecoration(border: Border(bottom: BorderSide(color: c.line)))
                  : null,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.rowTitle.copyWith(color: c.text),
                        ),
                        const SizedBox(height: 2),
                        subtitle,
                      ],
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 12), trailing!],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The quiet second line of a [MockRow]; [alert] (drawn first, in the
/// warning colour) is for "3 days late".
class MockSub extends StatelessWidget {
  const MockSub(this.text, {super.key, this.alert, this.strong});

  final String text;
  final String? alert;

  /// Drawn first in the accent ("Due today").
  final String? strong;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = AppText.tabular(AppText.sub).copyWith(color: c.text3);
    return Text.rich(
      TextSpan(
        children: [
          if (alert != null)
            TextSpan(
              text: alert,
              style: TextStyle(color: c.bad, fontWeight: FontWeight.w700),
            ),
          if (strong != null)
            TextSpan(
              text: strong,
              style: TextStyle(color: c.accent, fontWeight: FontWeight.w700),
            ),
          if ((alert != null || strong != null) && text.isNotEmpty) const TextSpan(text: ' · '),
          TextSpan(text: text),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

/// A filled text field as the forms draw it (56 px, the page colour, radius
/// 16), showing [text], or [hint] in the quiet colour.
class MockField extends StatelessWidget {
  const MockField({super.key, this.text, this.hint = ''});

  final String? text;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = AppText.rowTitle.copyWith(fontSize: 16, height: 24 / 16, fontWeight: FontWeight.w700);
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(16)),
      child: Text(text ?? hint, style: style.copyWith(color: text == null ? c.text3 : c.text)),
    );
  }
}
