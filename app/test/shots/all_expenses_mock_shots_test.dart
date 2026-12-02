/// Design-review pictures of All expenses (not built yet): one month of
/// spending from every pocket and every occasion together. See
/// `test/support/mock_kit.dart` for how to write them.
@Tags(['shots'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/features/add/add_styles.dart';
import 'package:spill_the_bills/features/charts/chart_parts.dart';
import 'package:spill_the_bills/features/home/home_list.dart';
import 'package:spill_the_bills/features/home/home_state.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/state/providers.dart';
import 'package:spill_the_bills/theme/symbols.dart';
import 'package:spill_the_bills/theme/text.dart';
import 'package:spill_the_bills/theme/tokens.dart';
import 'package:spill_the_bills/widgets/kit.dart';

import '../support/board.dart';
import '../support/mock_kit.dart';
import '../support/shots.dart';

const int _today = 20744; // 18 Oct 2026, the pinned test day

/// An occasion and what was spent on it in October:
/// (days before today, category, title, amount).
typedef _Spending = (int, String, String, int);

const String _coxEmoji = '\u{1F3D6}\u{FE0F}';
const String _weddingEmoji = '\u{1F48D}';

const List<_Spending> _cox = [
  (0, 'Snacks', 'Seafood dinner', 1850),
  (0, 'Shopping', 'Shell crafts', 950),
  (1, 'Gifts', 'Dried fish for family', 1200),
  (2, 'Transportation', 'Bus tickets', 3000),
  (2, 'Miscellaneous', 'Hotel, 2 nights', 5400),
];
const List<_Spending> _wedding = [(6, 'Gifts', 'Flowers and card', 1500), (8, 'Gifts', 'Wedding gift', 3500)];

/// A round month arrow on the accent card (Calendar's own).
class _Arrow extends StatelessWidget {
  const _Arrow(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: c.onFill, shape: BoxShape.circle),
      child: Icon(icon, size: 24, color: c.accentFill),
    );
  }
}

/// One place the money went (a pocket or an occasion): tile, name, kind,
/// amount, and a bar with its share of the month.
class _PlaceRow extends StatelessWidget {
  const _PlaceRow({
    required this.emoji,
    required this.name,
    required this.kind,
    required this.amount,
    required this.total,
    required this.max,
    required this.divider,
  });

  final String emoji;
  final String name;
  final String kind;
  final int amount;
  final int total;
  final int max;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Consumer(
      builder: (context, ref, _) {
        final fmt = ref.watch(amountFormatProvider);
        return SizedBox(
          height: 76,
          child: Row(
            children: [
              const SizedBox(width: 16),
              EmojiTile(emoji: emoji),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  height: 76,
                  margin: const EdgeInsets.only(right: 16),
                  decoration: divider
                      ? BoxDecoration(
                          border: Border(bottom: BorderSide(color: c.line)),
                        )
                      : null,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          // The name and, quieter, what it is: one line that
                          // takes all the room the amount leaves.
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: name),
                                  TextSpan(
                                    text: '  $kind',
                                    style: AppText.sub.copyWith(color: c.text3),
                                  ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.rowTitle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(fmt.format(amount), style: AppText.rowAmount),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 16,
                        child: Row(
                          children: [
                            Expanded(
                              child: ShareBar(fraction: amount / max, color: c.accent),
                            ),
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 44),
                              child: Text(
                                '${(amount * 100 / total).toStringAsFixed(1)}%',
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                softWrap: false,
                                style: ChartText.share(c),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// All expenses: the month's total over every pocket and occasion, where it
/// went, and every expense day by day, each one tagged when it belongs to an
/// occasion. [past] shows an earlier month (September, before the occasions),
/// with the "This month" pill that brings you back in one tap.
class _AllExpenses extends ConsumerWidget {
  const _AllExpenses({this.past = false});

  final bool past;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.watch(amountFormatProvider);
    final pocket = ref.watch(currentPocketProvider);
    final byId = ref.watch(categoriesByIdProvider);
    if (pocket == null || byId.isEmpty) return const SizedBox.shrink();
    final personal =
        ref
            .watch(
              expensesInRangeProvider((
                pocketId: pocket.id,
                from: monthStart(2026, past ? 9 : 10),
                to: monthEnd(2026, past ? 9 : 10),
              )),
            )
            .value ??
        const <Expense>[];

    // The occasions' expenses, with their category named "Snacks · 🏖️ Cox's
    // Bazar" so the row says where it belongs.
    final categories = {...byId};
    final extra = <Expense>[];
    void add(List<_Spending> list, String emoji, String name, int base) {
      for (var i = 0; i < list.length; i++) {
        final cat = categoryNamed(ref, list[i].$2);
        final tagged = base + cat.id;
        categories[tagged] = cat.copyWith(id: tagged, name: '${cat.name} · $emoji $name');
        extra.add(
          Expense(
            id: base + i,
            pocketId: pocket.id,
            categoryId: tagged,
            amount: list[i].$4 * 100,
            note: list[i].$3,
            day: _today - list[i].$1,
            createdAt: DateTime(2026, 10, 18, 23, 59 - i),
            updatedAt: DateTime(2026, 10, 18, 23, 59 - i),
          ),
        );
      }
    }

    if (!past) {
      add(_cox, _coxEmoji, "Cox's Bazar", 100000);
      add(_wedding, _weddingEmoji, "Niece's wedding", 200000);
    }
    final all = [...personal, ...extra];
    final total = totalOf(all);
    final coxTotal = _cox.fold<int>(0, (s, e) => s + e.$4) * 100;
    final weddingTotal = _wedding.fold<int>(0, (s, e) => s + e.$4) * 100;
    final personalTotal = totalOf(personal);

    return MockTabs(
      current: 1,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // "This month" sits at the right of the header, where Charts has
            // it: one tap back from any month, and clear of the month card.
            PageHeader(
              title: 'All expenses',
              actions: [
                NowPill(
                  visible: past,
                  label: 'This month',
                  semanticLabel: 'Back to this month',
                  onTap: () {},
                ),
              ],
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 24),
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
                            decoration: BoxDecoration(color: c.accentFill, borderRadius: BorderRadius.circular(24)),
                            child: Row(
                              children: [
                                const _Arrow(Symbols.chevron_left_rounded),
                                Expanded(
                                  child: Column(
                                    children: [
                                      Text(
                                        past ? 'September 2026' : 'October 2026',
                                        style: boardText(15, 20, FontWeight.w700, color: c.onFillDim),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        fmt.format(total),
                                        style: boardText(36, 44, FontWeight.w800, letterSpacing: -0.8, color: c.onFill),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${all.length} expenses, everything counted',
                                        style: boardText(13.5, 20, FontWeight.w600, color: c.onFillDim),
                                      ),
                                    ],
                                  ),
                                ),
                                const _Arrow(Symbols.chevron_right_rounded),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: BandCard(
                            title: 'Where it went',
                            trailingText: past ? '1 pocket' : '1 pocket, 2 occasions',
                            child: Padding(
                              padding: BandCard.listPadding,
                              child: Column(
                                children: [
                                  _PlaceRow(
                                    emoji: pocket.emoji,
                                    name: pocket.name,
                                    kind: 'Pocket',
                                    amount: personalTotal,
                                    total: total,
                                    max: personalTotal,
                                    divider: !past,
                                  ),
                                  if (!past) ...[
                                    _PlaceRow(
                                      emoji: _coxEmoji,
                                      name: "Cox's Bazar",
                                      kind: 'Tour',
                                      amount: coxTotal,
                                      total: total,
                                      max: personalTotal,
                                      divider: true,
                                    ),
                                    _PlaceRow(
                                      emoji: _weddingEmoji,
                                      name: "Niece's wedding",
                                      kind: 'Gifts',
                                      amount: weddingTotal,
                                      total: total,
                                      max: personalTotal,
                                      divider: false,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                        for (final g in groupByDay(all))
                          DayCard(
                            group: g,
                            today: _today,
                            format: fmt,
                            categories: categories,
                            onRow: (_, _, {required held}) {},
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void main() {
  setUpAll(() async {
    await loadShotFonts();
    await loadMockIcons();
  });

  Future<AppDatabase> open(
    WidgetTester tester, {
    AppSettings settings = const AppSettings(),
    double height = 780,
  }) async {
    final db = await sampleDatabase(tester);
    await pumpApp(tester, db: db, location: Routes.home, settings: settings);
    await boardHeight(tester, height);
    return db;
  }

  testWidgets('all expenses: the Insights menu offers it', (tester) async {
    final db = await open(tester);
    await pushMock(tester, const Stack(children: [MockHome(), MockInsightsMenu()]));
    await saveBoard(tester, 'all_menu');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('all expenses: one month, everything', (tester) async {
    final db = await open(tester, height: 1320);
    await pushMock(tester, const _AllExpenses());
    await saveBoard(tester, 'all_screen');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('all expenses: an earlier month, with This month', (tester) async {
    final db = await open(tester, height: 1000);
    await pushMock(tester, const _AllExpenses(past: true));
    await saveBoard(tester, 'all_screen_past');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('all expenses: light Iris', (tester) async {
    final db = await open(
      tester,
      settings: const AppSettings(mood: Mood.iris, themeMode: AppThemeMode.light),
      height: 1320,
    );
    await pushMock(tester, const _AllExpenses());
    await saveBoard(tester, 'all_screen_light');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);
}
