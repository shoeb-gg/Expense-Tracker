/// Design-review pictures of a category's budget page (not built yet): opened
/// by holding a ringed emoji, or from "Budget" in the hold menu. See
/// `test/support/mock_kit.dart` for how to write them.
@Tags(['shots'])
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart' as ms;
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/core/format.dart';
import 'package:spill_the_bills/data/budgets_repo.dart';
import 'package:spill_the_bills/data/categories_repo.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/data/expenses_repo.dart';
import 'package:spill_the_bills/data/pockets_repo.dart';
import 'package:spill_the_bills/features/add/add_styles.dart';
import 'package:spill_the_bills/features/charts/chart_parts.dart';
import 'package:spill_the_bills/features/charts/column_chart.dart' show ChartScale;
import 'package:spill_the_bills/features/home/home_list.dart';
import 'package:spill_the_bills/router.dart';
import 'package:spill_the_bills/state/budgets.dart';
import 'package:spill_the_bills/state/providers.dart';
import 'package:spill_the_bills/theme/symbols.dart';
import 'package:spill_the_bills/theme/text.dart';
import 'package:spill_the_bills/theme/tokens.dart';
import 'package:spill_the_bills/widgets/budget_ring.dart';
import 'package:spill_the_bills/widgets/kit.dart';

import '../support/board.dart';
import '../support/mock_kit.dart';
import '../support/shots.dart';

const int _today = 20744; // 18 Oct 2026, the pinned test day
const YearMonth _thisMonth = (year: 2026, month: 10);

/// A month and what the category cost in it (minor units; this month: so far).
typedef _Month = ({YearMonth month, int spent});

/// The six months ending with [last], with what [categoryId] cost in each.
Future<List<_Month>> _sixMonths(WidgetTester tester, AppDatabase db, int categoryId, YearMonth last) async {
  final out = await tester.runAsync(() async {
    final pocket = (await PocketsRepo(db).defaultPocket()).id;
    return [
      for (var i = 5; i >= 0; i--)
        await () async {
          final m = addMonths(last.year, last.month, -i);
          final to = math.min(monthEnd(m.year, m.month), _today);
          return (month: m, spent: await ExpensesRepo(db).categoryTotal(pocket, categoryId, monthStart(m.year, m.month), to));
        }(),
    ];
  });
  return out!;
}

/// The status of a month against the budget: the words and their mark.
({String label, IconData icon}) _status(BudgetLevel level, {required bool past}) => switch (level) {
  BudgetLevel.ok => (label: past ? 'Stayed within' : 'On track', icon: ms.Symbols.check_circle_rounded),
  BudgetLevel.near => (label: past ? 'Just within' : 'Nearly used', icon: ms.Symbols.error_rounded),
  BudgetLevel.over => (label: past ? 'Went over' : 'Over budget', icon: ms.Symbols.error_rounded),
};

/// A round month arrow on the accent card (All expenses' own).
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

/// The category's tile, large, wearing its budget ring.
class _BigRing extends StatelessWidget {
  const _BigRing({required this.emoji, required this.use});

  final String emoji;
  final BudgetUse use;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return CustomPaint(
      foregroundPainter: BudgetRingPainter(
        progress: use.progress,
        color: budgetColor(c, use.level),
        track: c.budgetTrack,
        radius: 26,
        stroke: 5,
      ),
      child: EmojiTile(emoji: emoji, size: 88, radius: 26, emojiSize: 40),
    );
  }
}

/// "✓ On track": the month's state, its mark in the ring's colour.
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.level, required this.past});

  final BudgetLevel level;
  final bool past;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = budgetColor(c, level);
    final s = _status(level, past: past);
    return Container(
      height: 26,
      padding: const EdgeInsets.fromLTRB(6, 0, 10, 0),
      decoration: BoxDecoration(
        color: mix(color, c.surface, c.brightness == Brightness.light ? 0.2 : 0.16),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(s.icon, size: 16, color: color, fill: 1),
          const SizedBox(width: 4),
          Text(s.label, style: AppText.overline.copyWith(color: c.text, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// The last six months as columns against the dashed budget line. A column
/// takes the ring's colour of its month; the month shown is the last one,
/// with its amount over it and its name in bold.
class _SixMonths extends ConsumerWidget {
  const _SixMonths({required this.months, required this.budget});

  final List<_Month> months;
  final int budget;

  static const double _padTop = 22;
  static const double _plot = 140;
  static const double _padLeft = 34;
  static const double _inset = 4;
  static const double _width = 296;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.watch(amountFormatProvider);
    final n = months.length;
    final most = months.fold<int>(budget, (m, e) => math.max(m, e.spent));
    final scale = ChartScale.fit(most / 100);
    final pitch = (_width - _padLeft - 2 * _inset) / n;
    double x(int i) => _padLeft + _inset + pitch * (i + 0.5);
    double y(double minor) => _padTop + _plot - minor / 100 / scale.top * _plot;
    const bw = 24.0;
    final tick = AppText.tabular(AppText.caption.copyWith(fontSize: 10.5, height: 14 / 10.5, color: c.text3));
    final shownTick = tick.copyWith(color: c.text, fontWeight: FontWeight.w700);
    final valueStyle = AppText.tabular(
      AppText.caption.copyWith(fontSize: 11.5, height: 14 / 11.5, fontWeight: FontWeight.w700, color: c.text),
    );
    // The shown month's amount sits over its column; where that would touch
    // the dashed line, it moves up just clear of it.
    final dashY = y(budget.toDouble());
    var labelTop = y(months[n - 1].spent.toDouble()) - 20;
    if (labelTop + 18 > dashY - 3 && labelTop < dashY + 3) labelTop = dashY - 22;
    return SizedBox(
      width: _width,
      height: _padTop + _plot + 26,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _Lines(
                grid: [for (final v in scale.ticks) y(v * 100).roundToDouble() + 0.5],
                dash: y(budget.toDouble()).roundToDouble() + 0.5,
                left: _padLeft,
                right: _width,
                gridColor: c.line,
                dashColor: c.text2,
              ),
            ),
          ),
          for (final v in scale.ticks)
            Positioned(
              left: 0,
              top: y(v * 100) - 7,
              width: 28,
              child: Text(v == 0 ? '0' : compactAxisLabel(v, fmt), style: tick, textAlign: TextAlign.right),
            ),
          for (var i = 0; i < n; i++)
            if (months[i].spent > 0)
              Positioned(
                left: x(i) - bw / 2,
                top: y(months[i].spent.toDouble()),
                width: bw,
                height: _padTop + _plot - y(months[i].spent.toDouble()),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: budgetColor(c, BudgetUse.levelOf(months[i].spent, budget)),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
                ),
              ),
          // The shown month's amount over its column.
          // On a card-coloured backing, so the dashed line never runs
          // through it.
          Positioned(
            left: x(n - 1) - 30,
            top: labelTop,
            width: 60,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(4)),
                child: Text(fmt.formatWhole(months[n - 1].spent), style: valueStyle),
              ),
            ),
          ),
          for (var i = 0; i < n; i++)
            Positioned(
              left: x(i) - 20,
              top: _padTop + _plot + 8,
              width: 40,
              child: Text(
                monthShortName(months[i].month.month),
                style: i == n - 1 ? shownTick : tick,
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}

class _Lines extends CustomPainter {
  _Lines({
    required this.grid,
    required this.dash,
    required this.left,
    required this.right,
    required this.gridColor,
    required this.dashColor,
  });

  final List<double> grid;
  final double dash;
  final double left;
  final double right;
  final Color gridColor;
  final Color dashColor;

  @override
  void paint(Canvas canvas, Size size) {
    final g = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final yy in grid) {
      canvas.drawLine(Offset(left, yy), Offset(right, yy), g);
    }
    final d = Paint()
      ..color = dashColor
      ..strokeWidth = 1.5;
    for (var xx = left; xx < right; xx += 8) {
      canvas.drawLine(Offset(xx, dash), Offset(math.min(xx + 4, right), dash), d);
    }
  }

  @override
  bool shouldRepaint(_Lines old) => true;
}

/// The key of the column colours: words beside each colour.
class _Key extends StatelessWidget {
  const _Key();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget item(BudgetLevel level, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: budgetColor(c, level), borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(label, style: ChartText.key(c)),
      ],
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 16,
      runSpacing: 6,
      children: [
        item(BudgetLevel.ok, 'Within'),
        item(BudgetLevel.near, 'Nearly used'),
        item(BudgetLevel.over, 'Over'),
      ],
    );
  }
}

/// One expense of the month: its date tile, title and amount, and a bar
/// against the month's biggest (the category drill-down's rows).
class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({required this.expense, required this.title, required this.fraction, required this.divider});

  final Expense expense;
  final String title;
  final double fraction;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Consumer(
      builder: (context, ref, _) {
        final fmt = ref.watch(amountFormatProvider);
        return SizedBox(
          height: 68,
          child: Row(
            children: [
              const SizedBox(width: 16),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: c.tile, borderRadius: BorderRadius.circular(14)),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${dayOfMonth(expense.day)}',
                      style: AppText.tabular(AppText.dayTitle.copyWith(fontSize: 16, height: 18 / 16)),
                    ),
                    Text(
                      weekdayShortName(expense.day),
                      style: AppText.caption.copyWith(
                        fontSize: 10.5,
                        height: 13 / 10.5,
                        fontWeight: FontWeight.w600,
                        color: c.text3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  height: 68,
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
                          Expanded(
                            child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.rowTitle),
                          ),
                          const SizedBox(width: 8),
                          Text(fmt.format(expense.amount), style: AppText.rowAmount),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ShareBar(fraction: fraction, color: c.accent),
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

/// A category's budget page for one month: the month card (arrows, swipe),
/// the budget card with the big ring, the last six months, then the month's
/// expenses in the category.
class _BudgetPage extends ConsumerWidget {
  const _BudgetPage({required this.categoryName, required this.budget, required this.months});

  final String categoryName;

  /// Monthly budget, minor units.
  final int budget;

  /// Six months, oldest first; the last one is the month shown.
  final List<_Month> months;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.watch(amountFormatProvider);
    final pocket = ref.watch(currentPocketProvider);
    if (pocket == null || ref.watch(categoriesProvider).value == null) return const SizedBox.shrink();
    final category = categoryNamed(ref, categoryName);
    final shown = months.last;
    final ym = shown.month;
    final current = ym == _thisMonth;
    final end = monthEnd(ym.year, ym.month);
    final expenses =
        ref
            .watch(
              categoryExpensesProvider((
                pocketId: pocket.id,
                categoryId: category.id,
                from: monthStart(ym.year, ym.month),
                to: math.min(end, _today),
              )),
            )
            .value ??
        const <Expense>[];
    final use = BudgetUse(spent: shown.spent, budget: budget);
    final percent = (use.progress * 100).round();
    final daysLeft = end - _today + 1;
    final daysInIt = current ? _today - monthStart(ym.year, ym.month) + 1 : end - monthStart(ym.year, ym.month) + 1;

    final String big;
    final String bigWord;
    final String quiet;
    if (use.level == BudgetLevel.over) {
      big = fmt.format(use.overBy);
      bigWord = ' over';
      quiet = current
          ? '$daysLeft days to go · ${fmt.formatWhole((shown.spent / daysInIt).round())} spent a day'
          : 'Spent about ${fmt.formatWhole((shown.spent / daysInIt).round())} a day';
    } else {
      final left = budget - shown.spent;
      big = fmt.format(left);
      bigWord = current ? ' left' : ' left over';
      quiet = current
          ? '$daysLeft days to go · about ${fmt.formatWhole((left / daysLeft).floor())} a day'
          : 'Spent about ${fmt.formatWhole((shown.spent / daysInIt).round())} a day';
    }
    final biggest = expenses.fold<int>(1, (m, e) => math.max(m, e.amount));
    final pillRoom = NowPill.widthFor(context, 'This month');

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 60,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const BackRoundButton(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              EmojiTile(emoji: category.emoji, size: 28, radius: 9, emojiSize: 15),
                              const SizedBox(width: 8),
                              Flexible(
                                child: FitTitle(
                                  category.name,
                                  style: AppText.screenTitle.copyWith(height: 22 / 17),
                                  minScale: 0.65,
                                  textAlign: TextAlign.start,
                                ),
                              ),
                            ],
                          ),
                          FitTitle('Monthly budget', style: AppText.overline.copyWith(color: c.text3)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: pillRoom,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: NowPill(
                          visible: !current,
                          label: 'This month',
                          semanticLabel: 'Back to this month',
                          onTap: () {},
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
                    decoration: BoxDecoration(color: c.accentFill, borderRadius: BorderRadius.circular(24)),
                    child: Row(
                      children: [
                        const _Arrow(Symbols.chevron_left_rounded),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                monthYear(ym.year, ym.month),
                                style: boardText(15, 20, FontWeight.w700, color: c.onFillDim),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                fmt.format(shown.spent),
                                style: boardText(36, 44, FontWeight.w800, letterSpacing: -0.8, color: c.onFill),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'of ${fmt.formatWhole(budget)} · $percent% used',
                                style: boardText(13.5, 20, FontWeight.w600, color: c.onFillDim),
                              ),
                            ],
                          ),
                        ),
                        const _Arrow(Symbols.chevron_right_rounded),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  BandCard(
                    title: current ? 'This month' : monthName(ym.month),
                    trailing: Pill(
                      label: 'Edit budget',
                      height: 32,
                      leading: Icon(Symbols.edit_rounded, size: 16, color: c.text2),
                      onTap: () {},
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          _BigRing(emoji: category.emoji, use: use),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _StatusChip(level: use.level, past: !current),
                                const SizedBox(height: 8),
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: big,
                                        style: AppText.tabular(
                                          boardText(24, 30, FontWeight.w800, letterSpacing: -0.4, color: c.text),
                                        ),
                                      ),
                                      TextSpan(
                                        text: bigWord,
                                        style: boardText(15, 30, FontWeight.w700, color: c.text2),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(quiet, style: AppText.tabular(AppText.sub.copyWith(color: c.text3))),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ChartCard(
                    child: Column(
                      children: [
                        ChartHeading(
                          title: 'Last 6 months',
                          keyLine: 'Dashed line = budget ${fmt.formatWhole(budget)}',
                        ),
                        const SizedBox(height: 12),
                        _SixMonths(months: months, budget: budget),
                        const SizedBox(height: 12),
                        const _Key(),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: CenteredNote('Tap a month to open it.', style: ChartText.hint(c)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  BandCard(
                    title: 'Expenses',
                    trailingText: expenseCount(expenses.length, fmt),
                    child: Padding(
                      padding: BandCard.listPadding,
                      child: Column(
                        children: [
                          for (var i = 0; i < expenses.length; i++)
                            _ExpenseRow(
                              expense: expenses[i],
                              title: expenses[i].note.isEmpty ? category.name : expenses[i].note,
                              fraction: expenses[i].amount / biggest,
                              divider: i < expenses.length - 1,
                            ),
                        ],
                      ),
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

/// Home's hold menu with "Budget" added under Details, over the held row
/// (the app's own row, ring and all), drawn like the app's menu.
class _HoldMenu extends StatelessWidget {
  const _HoldMenu({required this.rowRect, required this.row});

  final Rect rowRect;
  final Widget row;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget item(IconData icon, String label, {bool destructive = false}) => SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Icon(icon, size: 22, color: destructive ? c.bad : c.text3),
            const SizedBox(width: 12),
            Text(
              label,
              style: AppText.rowTitle.copyWith(
                color: destructive ? c.bad : c.text,
                fontWeight: destructive ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: c.scrimMenu)),
          Positioned.fromRect(
            rect: rowRect,
            child: Container(
              decoration: BoxDecoration(
                color: c.pop,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [cssShadow(y: 10, blur: 28, color: c.shadowMd)],
              ),
              child: row,
            ),
          ),
          Positioned(
            top: rowRect.bottom + 8,
            left: rowRect.right - 200,
            width: 200,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: c.pop,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [popupShadow(c)],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  item(Symbols.edit_rounded, 'Edit'),
                  item(Symbols.delete_rounded, 'Delete', destructive: true),
                  item(Symbols.info_rounded, 'Details'),
                  item(ms.Symbols.data_usage_rounded, 'Budget'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void main() {
  setUpAll(() async {
    await loadShotFonts();
    await loadMockIcons();
  });

  /// Sample data with a monthly budget of [budget] (whole units) on
  /// [category]; returns the database and the category's id.
  Future<(AppDatabase, int)> withBudget(WidgetTester tester, String category, int budget) async {
    final db = await sampleDatabase(tester);
    final id = await tester.runAsync(() async {
      final pocket = (await PocketsRepo(db).defaultPocket()).id;
      final cat = (await CategoriesRepo(db).all()).firstWhere((c) => c.name == category).id;
      await BudgetsRepo(db).set(pocket, cat, budget * 100);
      return cat;
    });
    return (db, id!);
  }

  Future<void> page(
    WidgetTester tester,
    String name, {
    required String category,
    required int budget,
    YearMonth month = _thisMonth,
    double height = 1500,
    AppSettings settings = const AppSettings(),
  }) async {
    final (db, id) = await withBudget(tester, category, budget);
    final months = await _sixMonths(tester, db, id, month);
    await pumpApp(tester, db: db, location: Routes.home, settings: settings);
    await boardHeight(tester, height);
    await pushMock(tester, _BudgetPage(categoryName: category, budget: budget * 100, months: months));
    await saveBoard(tester, name);
    await closeApp(tester, db);
  }

  testWidgets('budget view: the numbers it will show', (tester) async {
    final db = await sampleDatabase(tester);
    await tester.runAsync(() async {
      final cats = await CategoriesRepo(db).all();
      for (final name in ['Snacks', 'Shopping', 'Transportation', 'Groceries']) {
        final id = cats.firstWhere((c) => c.name == name).id;
        final pocket = (await PocketsRepo(db).defaultPocket()).id;
        final line = <String>[];
        for (var i = 5; i >= 0; i--) {
          final m = addMonths(2026, 10, -i);
          final to = math.min(monthEnd(m.year, m.month), _today);
          line.add('${m.month}:${await ExpensesRepo(db).categoryTotal(pocket, id, monthStart(m.year, m.month), to) ~/ 100}');
        }
        // ignore: avoid_print
        print('$name ${line.join(' ')}');
      }
    });
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('budget view: the hold menu offers Budget', (tester) async {
    final (db, snacks) = await withBudget(tester, 'Snacks', 6000);
    await pumpApp(tester, db: db, location: Routes.home);
    await boardHeight(tester, 780);
    await settle(tester);
    final held = find.byWidgetPredicate((w) => w is HomeExpenseRow && w.expense.categoryId == snacks).first;
    final row = tester.widget<HomeExpenseRow>(held);
    final rect = tester.getRect(held);
    await pushMock(
      tester,
      _HoldMenu(
        rowRect: rect,
        row: HomeExpenseRow(
          expense: row.expense,
          category: row.category,
          budget: row.budget,
          format: row.format,
          divider: false,
        ),
      ),
      opaque: false,
    );
    await saveBoard(tester, 'budget_menu');
    await closeApp(tester, db);
  }, skip: !mockShotsEnabled);

  testWidgets('budget view: this month, within', (tester) async {
    await page(tester, 'budget_page', category: 'Snacks', budget: 6000);
  }, skip: !mockShotsEnabled);

  testWidgets('budget view: this month, over', (tester) async {
    await page(tester, 'budget_page_over', category: 'Groceries', budget: 6000, height: 1060);
  }, skip: !mockShotsEnabled);

  testWidgets('budget view: an earlier month', (tester) async {
    await page(tester, 'budget_page_past', category: 'Snacks', budget: 6000, month: (year: 2026, month: 7), height: 1060);
  }, skip: !mockShotsEnabled);

  testWidgets('budget view: light Iris', (tester) async {
    await page(
      tester,
      'budget_page_light',
      category: 'Snacks',
      budget: 6000,
      settings: const AppSettings(mood: Mood.iris, themeMode: AppThemeMode.light),
    );
  }, skip: !mockShotsEnabled);
}
