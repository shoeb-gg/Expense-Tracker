import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/days.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../state/budgets.dart';
import '../../state/providers.dart';
import '../../theme/symbols.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/budget_ring.dart';
import '../../widgets/kit.dart';
import 'home_state.dart';

/// Called when an expense row is tapped ([held] false) or held ([held] true).
/// [rowContext] is the row's own context, for finding where it sits.
typedef ExpenseRowAction = void Function(Expense expense, BuildContext rowContext, {required bool held});

/// Called when the ringed emoji of an expense row is tapped: open the
/// budget page of its category. [rowContext] is the row's own context.
typedef ExpenseBudgetAction = void Function(Expense expense, BuildContext rowContext);

/// The scrolling part of Home for one month: [top] (what needs doing now:
/// bills to pay, open occasions), a card per day, then the "See September"
/// button. [expenses] is null while loading.
class HomeMonthList extends ConsumerWidget {
  const HomeMonthList({
    super.key,
    required this.pocket,
    required this.month,
    required this.expenses,
    required this.onRow,
    required this.onSeePrevious,
    this.onBudget,
    this.top = const [],
  });

  final Pocket pocket;
  final YearMonth month;
  final List<Expense>? expenses;
  final ExpenseRowAction onRow;

  /// A tap on a row's ringed emoji (see [DayCard.onBudget]).
  final ExpenseBudgetAction? onBudget;
  final VoidCallback onSeePrevious;

  /// Cards above the day cards. Each takes no room when it has nothing to
  /// show, and pads itself like a day card (16 px sides, 12 px above).
  final List<Widget> top;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = expenses;
    if (list == null) return const SizedBox.expand();
    final today = ref.watch(todayProvider);
    final fmt = ref.watch(amountFormatProvider);
    final categories = ref.watch(categoriesByIdProvider);
    final span = ref.watch(daySpanProvider(pocket.id)).value;
    final first = span?.first;
    final hasEarlier = first != null && first < monthStart(month.year, month.month);
    final groups = groupByDay(list);
    final previous = stepMonth(month, -1);
    // The rings of the categories with a budget, for the month shown.
    final budgets = ref.watch(
      budgetUsesProvider((pocketId: pocket.id, monthStart: monthStart(month.year, month.month))),
    );

    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ...top,
          if (groups.isEmpty)
            EmptyMonthCard(
              title: span != null && first == null
                  ? 'Nothing in ${pocket.name} yet'
                  : 'Nothing spent in ${monthName(month.month)}',
              message: span != null && first == null
                  ? 'Tap + to add its first expense.'
                  : monthIndex(month) == monthIndex(yearMonthOfDay(today))
                  ? 'Tap + to add an expense.'
                  : 'Swipe or pick another month.',
            ),
          for (final g in groups)
            DayCard(
              group: g,
              today: today,
              format: fmt,
              categories: categories,
              budgets: budgets,
              onRow: onRow,
              onBudget: onBudget,
            ),
          if (hasEarlier)
            SeeMonthButton(
              label: previous.year == month.year
                  ? 'See ${monthName(previous.month)}'
                  : 'See ${monthYear(previous.year, previous.month)}',
              onTap: onSeePrevious,
            ),
        ],
      ),
    );
  }
}

/// One day on Home (PocketHome board): a 60 px strip with the date badge,
/// "Today" / weekday, the day total, then the day's expenses.
class DayCard extends StatelessWidget {
  const DayCard({
    super.key,
    required this.group,
    required this.today,
    required this.format,
    required this.categories,
    this.budgets = const <int, BudgetUse>{},
    this.tagOf,
    required this.onRow,
    this.onBudget,
  });

  final DayGroup group;
  final int today;
  final AmountFormat format;
  final Map<int, ExpenseCategory> categories;

  /// Budget use by category id, for the categories that have a budget.
  final Map<int, BudgetUse> budgets;

  /// Where an expense belongs ("🏖️ Cox's Bazar"), shown on its second line;
  /// null for no tag. All expenses uses it: its days mix pockets and
  /// occasions.
  final String? Function(Expense expense)? tagOf;
  final ExpenseRowAction onRow;

  /// A tap on a row's emoji while it wears a budget ring; null: the emoji is
  /// part of the row (a tap opens the details).
  final ExpenseBudgetAction? onBudget;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final day = group.day;
    final isToday = day == today;
    final date = dateOfDay(day);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: CardClip(
        borderRadius: BorderRadius.circular(20),
        child: ColoredBox(
          color: c.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                container: true,
                label:
                    '${weekdayName(day)}, ${monthName(date.month)} '
                    '${date.day}, total ${format.format(group.total)}',
                child: ExcludeSemantics(
                  child: Container(
                    height: 60,
                    color: c.surface2,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isToday ? c.accentFill : c.accentSoft,
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Text(
                            '${date.day}',
                            style: AppText.badgeNumber.copyWith(color: isToday ? c.onFill : c.accent),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _StripTexts(
                            top: Text(
                              dayLabel(day, today),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.dayTitle.copyWith(color: c.text),
                            ),
                            bottom: Text(
                              daySubLabel(day, today),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.sub.copyWith(color: c.text3),
                            ),
                            alignEnd: false,
                          ),
                        ),
                        const SizedBox(width: 12),
                        _StripTexts(
                          top: Text(format.format(group.total), style: AppText.dayTotal.copyWith(color: c.accent)),
                          bottom: Text('Total', style: AppText.sub.copyWith(color: c.text3)),
                          alignEnd: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: BandCard.listPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < group.expenses.length; i++)
                      Builder(
                        builder: (rowContext) {
                          final e = group.expenses[i];
                          return HomeExpenseRow(
                            expense: e,
                            category: categories[e.categoryId],
                            budget: budgets[e.categoryId],
                            tag: tagOf?.call(e),
                            format: format,
                            divider: i < group.expenses.length - 1,
                            onTap: () => onRow(e, rowContext, held: false),
                            onLongPress: () => onRow(e, rowContext, held: true),
                            onBudget: onBudget == null || budgets[e.categoryId] == null
                                ? null
                                : () => onBudget!(e, rowContext),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two stacked lines of the day strip (20 px, 3 px gap, 16 px), lifted 1 px
/// as in the mockup.
class _StripTexts extends StatelessWidget {
  const _StripTexts({required this.top, required this.bottom, required this.alignEnd});

  final Widget top;
  final Widget bottom;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: const Offset(0, -1),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [top, const SizedBox(height: 3), bottom],
      ),
    );
  }
}

/// An expense on Home: the category's emoji tile, the title (or the category
/// when there is no title) with the category under it, and the amount. A
/// category with a budget wears the budget ring of Add expense on its tile.
/// With a [tag] the second line also says where the expense belongs:
/// "Snacks · 🏖️ Cox's Bazar", or the tag alone under a category name.
/// With [onBudget] a tap on the ringed emoji opens the category's budget
/// page; a tap anywhere else is the row's.
class HomeExpenseRow extends StatelessWidget {
  const HomeExpenseRow({
    super.key,
    required this.expense,
    required this.category,
    this.budget,
    this.tag,
    required this.format,
    this.divider = true,
    this.onTap,
    this.onLongPress,
    this.onBudget,
  });

  final Expense expense;
  final ExpenseCategory? category;

  /// The pocket or occasion it belongs to, when the list mixes several.
  final String? tag;

  /// The month's use of the category's budget; null when it has none.
  final BudgetUse? budget;
  final AmountFormat format;
  final bool divider;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// A tap on the emoji while it wears its ring.
  final VoidCallback? onBudget;

  /// The row's title: the expense title, else the category name.
  static String titleOf(Expense e, ExpenseCategory? category) {
    final note = e.note.trim();
    return note.isNotEmpty ? note : (category?.name ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final note = expense.note.trim();
    final categoryName = category?.name ?? '';
    final tile = EmojiTile(emoji: category?.emoji ?? '');
    final budget = this.budget;
    final tag = this.tag;
    final onBudget = this.onBudget;
    final ringed = budget == null
        ? null
        : CustomPaint(
            foregroundPainter: BudgetRingPainter(
              progress: budget.progress,
              color: budgetColor(context.colors, budget.level),
              track: context.colors.budgetTrack,
              // The tile's own corners (44 px, 14 px radius).
              radius: 14,
            ),
            child: tile,
          );
    return ListRow(
      title: note.isNotEmpty ? note : categoryName,
      subtitle: note.isEmpty
          ? tag
          : tag == null
          ? categoryName
          : null,
      subtitleWidget: note.isNotEmpty && tag != null ? _PlaceLine(category: categoryName, place: tag) : null,
      leading: ringed == null
          ? tile
          : onBudget == null
          ? ringed
          : Semantics(
              // Its own button, apart from the row's.
              container: true,
              button: true,
              label: '$categoryName budget',
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onBudget, child: ringed),
            ),
      trailingText: format.format(expense.amount),
      divider: divider,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

/// The quiet line of a row that also says where the expense belongs:
/// "Snacks · 🏖️ Cox's Bazar". When both do not fit on the line (a long
/// category name, large text) only the place shows: the tile's emoji already
/// stands for the category, and the place is what this line is for.
class _PlaceLine extends StatelessWidget {
  const _PlaceLine({required this.category, required this.place});

  final String category;
  final String place;

  @override
  Widget build(BuildContext context) {
    final style = AppText.sub.copyWith(color: context.colors.text3);
    return LayoutBuilder(
      builder: (context, box) {
        final both = '$category · $place';
        final measured = DefaultTextStyle.of(context).style.merge(style);
        final fits = titleWidth(context, both, measured) <= box.maxWidth;
        return Text(fits ? both : place, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
      },
    );
  }
}

/// The "‹ See September" pill at the end of the list (previous month).
class SeeMonthButton extends StatelessWidget {
  const SeeMonthButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Center(
        child: SizedBox(
          height: 40,
          child: Pressable(
            onTap: onTap,
            color: c.surface,
            borderRadius: BorderRadius.circular(20),
            border: edgeBorder(c),
            shadows: liftShadows(c),
            child: Padding(
              padding: const EdgeInsets.only(left: 10, right: 18),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Symbols.chevron_left_rounded, size: 20, color: c.text),
                  const SizedBox(width: 4),
                  Text(label, style: AppText.segment.copyWith(color: c.text)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Home with no expenses in the month (not drawn in the mockup): a day-card
/// sized card with a receipt icon, a bold line and a quiet line.
class EmptyMonthCard extends StatelessWidget {
  const EmptyMonthCard({super.key, required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: MessageCard(icon: Symbols.receipt_long_rounded, title: title, message: message),
    );
  }
}
