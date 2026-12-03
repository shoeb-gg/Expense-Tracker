import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/days.dart';
import '../../core/format.dart';
import '../../core/text_wrap.dart';
import '../../data/db.dart';
import '../../router.dart';
import '../../state/budgets.dart';
import '../../state/pocket_line.dart';
import '../../state/providers.dart';
import '../../theme/symbols.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/budget_ring.dart';
import '../../widgets/kit.dart';
import '../add/add_styles.dart';
import '../all_expenses/month_card.dart';
import '../charts/category_screen.dart' show CategoryExpenseRow;
import '../charts/chart_parts.dart';
import '../charts/column_chart.dart' show ChartScale;
import '../home/home_state.dart';
import 'budget_logic.dart';

/// A category's budget page (`/budget/:id?pocket=&day=`), opened by tapping
/// a ringed emoji on Home, from "Budget" in Home's hold menu, or by holding
/// a ringed tile on Add and Edit expense.
///
/// One month at a time, in [pocketId] (null: the pocket in use), opening on
/// the month of [day] (null: this month): the month card (the arrows, a
/// swipe and the month pop-up change the month; "This month" in the header
/// comes back), the budget card (the big ring, the status, what is left or
/// over, "Edit budget"), the last six months against the budget (a tap opens
/// a month), then the month's expenses in the category.
class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key, required this.categoryId, this.pocketId, this.day});

  final int categoryId;
  final int? pocketId;
  final int? day;

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  /// The month shown; null follows today's month.
  YearMonth? _month;
  YearMonth? _lastMonth;
  bool _forward = true;

  YearMonth get _thisMonth => yearMonthOfDay(ref.read(todayProvider));

  @override
  void initState() {
    super.initState();
    final day = widget.day;
    if (day != null && yearMonthOfDay(day) != _thisMonth) _month = yearMonthOfDay(day);
  }

  void _show(YearMonth month) => setState(() => _month = month == _thisMonth ? null : month);

  void _step(int delta) => _show(stepMonth(_month ?? _thisMonth, delta));

  void _onSwipe(SwipeEvent e) {
    if (e.axis != Axis.horizontal) return;
    _step(e.next ? 1 : -1);
  }

  Future<void> _pickMonth() async {
    final shown = _month ?? _thisMonth;
    final picked = await showMonthPicker(context, year: shown.year, month: shown.month);
    if (picked == null || !mounted) return;
    _show((year: picked.$1, month: picked.$2));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final today = ref.watch(todayProvider);
    final thisMonth = yearMonthOfDay(today);
    final month = _month ?? thisMonth;
    final last = _lastMonth;
    if (last != null && last != month) _forward = monthIndex(month) > monthIndex(last);
    _lastMonth = month;

    final categories = ref.watch(categoriesProvider).value;
    final category = categories?.where((e) => e.id == widget.categoryId).firstOrNull;
    final pocketId = widget.pocketId ?? ref.watch(currentPocketIdProvider);
    final places = ref.watch(placesProvider).value;
    final pocket = pocketId == null ? null : places?[pocketId];

    if ((categories != null && category == null) || (places != null && pocket == null && pocketId != null)) {
      return Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SubHeader(title: 'Budget'),
              Expanded(
                child: NotFoundCard(thing: category == null ? 'Category' : 'Pocket', icon: Symbols.category_rounded),
              ),
            ],
          ),
        ),
      );
    }
    if (category == null || pocket == null) return Scaffold(backgroundColor: c.bg);

    final pockets = ref.watch(pocketsProvider).value ?? const <Pocket>[];
    final pocketLine = pocketLabel(pocket.groupId != null ? pocket : pocketWhenSeveral(pockets, pocket));
    final budgets = ref.watch(pocketBudgetsProvider(pocket.id)).value;
    final days = sixMonthDays(month);
    final expenses = ref
        .watch(categoryExpensesProvider((pocketId: pocket.id, categoryId: category.id, from: days.from, to: days.to)))
        .value;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              category: category,
              subtitle: pocketLine.isEmpty ? 'Monthly budget' : 'Monthly budget · $pocketLine',
              showNow: month != thisMonth,
              onNow: () => _show(thisMonth),
            ),
            Expanded(
              child: SwipeArea(
                onSwipe: _onSwipe,
                child: Builder(
                  builder: (inner) => SlideSwitcher(
                    pageKey: month,
                    forward: _forward,
                    child: expenses == null || budgets == null
                        ? const SizedBox.expand()
                        : _MonthPage(
                            category: category,
                            pocket: pocket,
                            pocketLine: pocketLine,
                            month: month,
                            budget: budgets[category.id],
                            expenses: expenses,
                            onPrevious: () => _step(-1),
                            onNext: () => _step(1),
                            onMonth: () {
                              if (SwipeArea.swipedRecently(inner)) return;
                              unawaited(_pickMonth());
                            },
                            onOpenMonth: (m) {
                              if (SwipeArea.swipedRecently(inner)) return;
                              _show(m);
                            },
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Back, the category (its tile and name over "Monthly budget"), and room
/// at the right for "This month", kept whether or not it shows so the name
/// never moves.
class _Header extends StatelessWidget {
  const _Header({required this.category, required this.subtitle, required this.showNow, required this.onNow});

  final ExpenseCategory category;
  final String subtitle;
  final bool showNow;
  final VoidCallback onNow;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: 60,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            const BackRoundButton(),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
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
                    FitTitle(subtitle, style: AppText.overline.copyWith(color: c.text3)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: NowPill.widthFor(context, 'This month'),
              child: Align(
                alignment: Alignment.centerRight,
                child: NowPill(
                  visible: showNow,
                  label: 'This month',
                  semanticLabel: 'Back to this month',
                  onTap: onNow,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One month of the page.
class _MonthPage extends ConsumerWidget {
  const _MonthPage({
    required this.category,
    required this.pocket,
    required this.pocketLine,
    required this.month,
    required this.budget,
    required this.expenses,
    required this.onPrevious,
    required this.onNext,
    required this.onMonth,
    required this.onOpenMonth,
  });

  final ExpenseCategory category;
  final Pocket pocket;

  /// "👛 Personal" when there is a pocket to tell apart, else ''.
  final String pocketLine;
  final YearMonth month;

  /// The monthly budget (minor units); null when the category has none here.
  final int? budget;

  /// The category's expenses of the six months up to [month], newest first.
  final List<Expense> expenses;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onMonth;
  final ValueChanged<YearMonth> onOpenMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.watch(amountFormatProvider);
    final today = ref.watch(todayProvider);
    final months = lastSixMonths(month, expenses);
    final spent = months.last.spent;
    final mine = [
      for (final e in expenses)
        if (yearMonthOfDay(e.day) == month) e,
    ];
    final biggest = mine.fold<int>(1, (m, e) => math.max(m, e.amount));
    final budget = this.budget;
    final time = monthTimeOf(month, today);
    final title = time == MonthTime.current
        ? 'This month'
        : month.year == yearOfDay(today)
        ? monthName(month.month)
        : monthYear(month.year, month.month);
    void editBudget() => unawaited(context.push(Routes.editCategory(category.id, pocket: pocket.id)));

    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 2, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          MonthCard(
            label: monthYear(month.year, month.month),
            total: fmt.format(spent),
            note: budget == null ? 'No budget' : budgetUsedLine(spent: spent, budget: budget, format: fmt),
            onPrevious: onPrevious,
            onNext: onNext,
            onLabel: onMonth,
          ),
          const SizedBox(height: 12),
          if (budget == null)
            BandCard(
              title: title,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      pocketLine.isEmpty
                          ? '${category.name} has no monthly budget.'
                          : '${category.name} has no monthly budget in ${pocket.name}.',
                      style: AppText.body.copyWith(color: c.text2),
                    ),
                    const SizedBox(height: 12),
                    PrimaryButton(
                      label: 'Set a budget',
                      icon: Symbols.edit_rounded,
                      tone: ButtonTone.quiet,
                      onPressed: editBudget,
                    ),
                  ],
                ),
              ),
            )
          else ...[
            _BudgetCard(
              title: title,
              emoji: category.emoji,
              use: BudgetUse(spent: spent, budget: budget),
              time: time,
              figure: budgetFigure(spent: spent, budget: budget, month: month, today: today, format: fmt),
              onEdit: editBudget,
            ),
            const SizedBox(height: 12),
            ChartCard(
              child: Column(
                children: [
                  ChartHeading(title: 'Last 6 months', keyLine: 'Dashed line = budget ${fmt.format(budget)}'),
                  const SizedBox(height: 12),
                  BudgetMonthsChart(months: months, budget: budget, onMonth: onOpenMonth),
                  const SizedBox(height: 12),
                  const _ColourKey(),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: CenteredNote('Tap a month to open it.', style: ChartText.hint(c)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          BandCard(
            title: 'Expenses',
            trailingText: mine.isEmpty ? null : expenseCount(mine.length, fmt),
            child: Padding(
              padding: BandCard.listPadding,
              child: mine.isEmpty
                  ? EmptyNote('Nothing spent on ${category.name} in ${monthName(month.month)}.')
                  : Column(
                      children: [
                        for (var i = 0; i < mine.length; i++)
                          CategoryExpenseRow(
                            expense: mine[i],
                            title: mine[i].note.isEmpty ? category.name : mine[i].note,
                            amount: fmt.format(mine[i].amount),
                            fraction: mine[i].amount / biggest,
                            color: c.accent,
                            divider: i < mine.length - 1,
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The month against the budget: the category's tile large in its ring, the
/// status, and what is left or over with a note under it.
class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.title,
    required this.emoji,
    required this.use,
    required this.time,
    required this.figure,
    required this.onEdit,
  });

  final String title;
  final String emoji;
  final BudgetUse use;
  final MonthTime time;
  final BudgetFigure figure;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return BandCard(
      title: title,
      trailing: Pill(
        label: 'Edit budget',
        height: 32,
        leading: Icon(Symbols.edit_rounded, size: 16, color: c.text2),
        onTap: onEdit,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            ExcludeSemantics(
              child: CustomPaint(
                foregroundPainter: BudgetRingPainter(
                  progress: use.progress,
                  color: budgetColor(c, use.level),
                  track: c.budgetTrack,
                  radius: 26,
                  stroke: 5,
                ),
                child: EmojiTile(emoji: emoji, size: 88, radius: 26, emojiSize: 40),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StatusChip(level: use.level, time: time),
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: figure.amount,
                          style: boardText(24, 30, FontWeight.w800, letterSpacing: -0.4, tabular: true, color: c.text),
                        ),
                        TextSpan(
                          text: ' ${figure.word}',
                          style: boardText(15, 30, FontWeight.w700, color: c.text2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    keepLastWordsTogether(figure.note),
                    style: AppText.tabular(AppText.sub.copyWith(color: c.text3)),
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

/// "✓ On track": the month's status, its mark in the ring's colour.
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.level, required this.time});

  final BudgetLevel level;
  final MonthTime time;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // A month still to come is quiet, unless its expenses are over already.
    final future = time == MonthTime.future && level != BudgetLevel.over;
    final color = future ? c.text3 : budgetColor(c, level);
    final icon = future
        ? Symbols.calendar_month_rounded
        : level == BudgetLevel.ok
        ? Symbols.check_circle_rounded
        : Symbols.error_rounded;
    return Container(
      constraints: const BoxConstraints(minHeight: 26),
      padding: const EdgeInsets.fromLTRB(6, 3, 10, 3),
      decoration: BoxDecoration(
        color: future ? c.surface2 : mix(color, c.surface, c.brightness == Brightness.light ? 0.2 : 0.16),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color, fill: 1),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              budgetStatusLabel(level, time),
              style: AppText.overline.copyWith(color: c.text, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// The six months up to the one shown, as columns against the dashed
/// budget line. Each column takes its month's ring colour; the month shown
/// is the last, with its amount over it and its name in bold. Tapping
/// another column opens that month.
class BudgetMonthsChart extends ConsumerWidget {
  const BudgetMonthsChart({super.key, required this.months, required this.budget, required this.onMonth});

  final List<MonthSpend> months;

  /// Minor units.
  final int budget;
  final ValueChanged<YearMonth> onMonth;

  static const double _padTop = 22;
  static const double _plot = 140;
  static const double _padLeft = 34;
  static const double _axis = 28;
  static const double _inset = 4;
  static const double _bar = 24;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.watch(amountFormatProvider);
    final scaler = MediaQuery.textScalerOf(context);
    final n = months.length;
    final most = months.fold<int>(budget, (m, e) => math.max(m, e.spent));
    final scale = ChartScale.fit(most / 100);
    double y(int minor) => _padTop + _plot - minor / 100 / scale.top * _plot;
    final tick = AppText.tabular(AppText.caption.copyWith(fontSize: 10.5, height: 14 / 10.5, color: c.text3));
    final shownTick = tick.copyWith(color: c.text, fontWeight: FontWeight.w700);
    final valueStyle = AppText.tabular(
      AppText.caption.copyWith(fontSize: 11.5, height: 14 / 11.5, fontWeight: FontWeight.w700, color: c.text),
    );
    final tickRoom = scaler.scale(14) + 12;

    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final pitch = (width - _padLeft - 2 * _inset) / n;
        double x(int i) => _padLeft + _inset + pitch * (i + 0.5);
        // The shown month's amount sits over its column; where that would
        // touch the dashed line, it moves up just clear of it.
        final dashY = y(budget);
        final labelHeight = scaler.scale(14) + 4;
        var labelTop = y(months.last.spent) - labelHeight - 2;
        if (labelTop + labelHeight > dashY - 3 && labelTop < dashY + 3) labelTop = dashY - labelHeight - 4;

        return SizedBox(
          width: width,
          height: _padTop + _plot + tickRoom,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _Lines(
                    grid: [for (final v in scale.ticks) y((v * 100).round()).roundToDouble() + 0.5],
                    dash: dashY.roundToDouble() + 0.5,
                    left: _padLeft,
                    gridColor: c.line,
                    dashColor: c.text2,
                  ),
                ),
              ),
              for (final v in scale.ticks)
                Positioned(
                  left: 0,
                  top: y((v * 100).round()) - 7,
                  width: _axis,
                  height: 14,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(v == 0 ? '0' : compactAxisLabel(v, fmt), style: tick, maxLines: 1),
                  ),
                ),
              for (var i = 0; i < n; i++)
                if (months[i].spent > 0)
                  Positioned(
                    left: x(i) - _bar / 2,
                    top: y(months[i].spent),
                    width: _bar,
                    height: _padTop + _plot - y(months[i].spent),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: budgetColor(c, BudgetUse.levelOf(months[i].spent, budget)),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ),
                  ),
              if (months.last.spent > 0)
                Positioned(
                  left: x(n - 1) - pitch,
                  top: labelTop,
                  width: pitch * 2,
                  child: ExcludeSemantics(
                    child: Center(
                      // On the card's colour, so a grid line never runs
                      // through it.
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(4)),
                        child: Text(fmt.formatWhole(months.last.spent), style: valueStyle, maxLines: 1),
                      ),
                    ),
                  ),
                ),
              for (var i = 0; i < n; i++)
                Positioned(
                  left: x(i) - pitch / 2,
                  top: _padTop + _plot + 8,
                  width: pitch,
                  child: ExcludeSemantics(
                    child: Text(
                      monthShortName(months[i].month.month),
                      style: i == n - 1 ? shownTick : tick,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                    ),
                  ),
                ),
              // A tap on a column, its space or its name opens that month.
              for (var i = 0; i < n; i++)
                Positioned(
                  left: x(i) - pitch / 2,
                  top: 0,
                  width: pitch,
                  bottom: 0,
                  child: Semantics(
                    button: i < n - 1,
                    selected: i == n - 1,
                    label: _spoken(months[i], fmt),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: i == n - 1 ? null : () => onMonth(months[i].month),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// "May 2026, 4,175, within budget".
  String _spoken(MonthSpend m, AmountFormat fmt) {
    final state = switch (BudgetUse.levelOf(m.spent, budget)) {
      BudgetLevel.ok => 'within budget',
      BudgetLevel.near => 'nearly all of the budget',
      BudgetLevel.over => 'over budget',
    };
    return '${monthYear(m.month.year, m.month.month)}, ${fmt.format(m.spent)}, $state';
  }
}

class _Lines extends CustomPainter {
  _Lines({
    required this.grid,
    required this.dash,
    required this.left,
    required this.gridColor,
    required this.dashColor,
  });

  final List<double> grid;
  final double dash;
  final double left;
  final Color gridColor;
  final Color dashColor;

  @override
  void paint(Canvas canvas, Size size) {
    final g = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final y in grid) {
      canvas.drawLine(Offset(left, y), Offset(size.width, y), g);
    }
    final d = Paint()
      ..color = dashColor
      ..strokeWidth = 1.5;
    for (var x = left; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, dash), Offset(math.min(x + 4, size.width), dash), d);
    }
  }

  @override
  bool shouldRepaint(_Lines old) =>
      old.dash != dash ||
      old.left != left ||
      old.gridColor != gridColor ||
      old.dashColor != dashColor ||
      old.grid.length != grid.length ||
      [for (var i = 0; i < grid.length; i++) old.grid[i] != grid[i]].any((b) => b);
}

/// The key of the column colours: words beside each colour.
class _ColourKey extends StatelessWidget {
  const _ColourKey();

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
      children: [item(BudgetLevel.ok, 'Within'), item(BudgetLevel.near, 'Nearly used'), item(BudgetLevel.over, 'Over')],
    );
  }
}
