/// The words and numbers of a category's budget page: where a month stands
/// against the budget, what is left or over, and the last six months.
library;

import 'dart:math' as math;

import '../../core/days.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../state/budgets.dart';
import '../home/home_state.dart' show monthIndex;

/// Where a month is against today.
enum MonthTime { past, current, future }

/// Whether [month] is before, at or after the month of [today].
MonthTime monthTimeOf(YearMonth month, int today) {
  final shown = monthIndex(month);
  final now = monthIndex(yearMonthOfDay(today));
  if (shown < now) return MonthTime.past;
  if (shown > now) return MonthTime.future;
  return MonthTime.current;
}

/// The status of a month against its budget: "On track", "Nearly used",
/// "Over budget"; once the month is over "Stayed within", "Just within",
/// "Went over"; a month still to come "Not started" (or "Over budget" when
/// its expenses already are).
String budgetStatusLabel(BudgetLevel level, MonthTime time) => switch (time) {
  MonthTime.future => level == BudgetLevel.over ? 'Over budget' : 'Not started',
  MonthTime.current => switch (level) {
    BudgetLevel.ok => 'On track',
    BudgetLevel.near => 'Nearly used',
    BudgetLevel.over => 'Over budget',
  },
  MonthTime.past => switch (level) {
    BudgetLevel.ok => 'Stayed within',
    BudgetLevel.near => 'Just within',
    BudgetLevel.over => 'Went over',
  },
};

/// How much of the budget is used, in whole percent: rounded down while
/// within it (so "100% used" means all of it), rounded up once over (so an
/// overspend never reads "100%").
int budgetPercent(int spent, int budget) {
  if (spent <= budget) return spent * 100 ~/ budget;
  return math.max(101, (spent * 100 / budget).ceil());
}

/// The month card's line under the amount: "of 6,000 · 46% used".
String budgetUsedLine({required int spent, required int budget, required AmountFormat format}) =>
    'of ${format.format(budget)} · ${budgetPercent(spent, budget)}% used';

/// "1 day", "14 days".
String dayCount(int n) => n == 1 ? '1 day' : '$n days';

/// The big figure of the budget card ([amount] then [word]: "3,230 left",
/// "540 over", "400 left over") and the quiet [note] under it.
typedef BudgetFigure = ({String amount, String word, String note});

/// The budget card's figure for [month], [spent] of [budget] (minor units):
///
/// * this month: what is left and, for the days to go (today included),
///   about how much a day keeps within it, rounded down; once over, by how
///   much, and how much a day was spent so far (rounded down);
/// * an earlier month: what was left over, or by how much it went over, and
///   about how much a day was spent;
/// * a month still to come: the whole budget, and the day it starts; once
///   it has expenses, what is left of it or by how much it is over.
BudgetFigure budgetFigure({
  required int spent,
  required int budget,
  required YearMonth month,
  required int today,
  required AmountFormat format,
}) {
  final first = monthStart(month.year, month.month);
  final last = monthEnd(month.year, month.month);
  final over = spent > budget;
  // Whole units, rounded down: "about 230 a day" never promises more.
  String perDay(int minor, int days) => format.formatWhole(minor ~/ days ~/ 100 * 100);
  switch (monthTimeOf(month, today)) {
    case MonthTime.future:
      final starts = 'Starts ${monthName(month.month)} 1';
      if (spent == 0) return (amount: format.format(budget), word: 'to spend', note: starts);
      return (amount: format.format(over ? spent - budget : budget - spent), word: over ? 'over' : 'left', note: starts);
    case MonthTime.current:
      final daysLeft = last - today + 1;
      final daysGone = today - first + 1;
      if (over) {
        return (
          amount: format.format(spent - budget),
          word: 'over',
          note: '${dayCount(daysLeft)} to go · ${perDay(spent, daysGone)} spent a day',
        );
      }
      final left = budget - spent;
      return (
        amount: format.format(left),
        word: 'left',
        note: left == 0
            ? '${dayCount(daysLeft)} to go · all of it used'
            : '${dayCount(daysLeft)} to go · about ${perDay(left, daysLeft)} a day',
      );
    case MonthTime.past:
      final days = last - first + 1;
      return (
        amount: format.format(over ? spent - budget : budget - spent),
        word: over ? 'over' : 'left over',
        note: spent == 0 ? 'Nothing spent' : 'Spent about ${perDay(spent, days)} a day',
      );
  }
}

/// A month and what the category cost in it (minor units).
typedef MonthSpend = ({YearMonth month, int spent});

/// The six months ending with [month], oldest first, each with what
/// [expenses] (one category's, any days) cost in it.
List<MonthSpend> lastSixMonths(YearMonth month, Iterable<Expense> expenses) {
  final months = [for (var i = 5; i >= 0; i--) addMonths(month.year, month.month, -i)];
  final totals = <int, int>{};
  for (final e in expenses) {
    final key = monthIndex(yearMonthOfDay(e.day));
    totals[key] = (totals[key] ?? 0) + e.amount;
  }
  return [for (final m in months) (month: m, spent: totals[monthIndex(m)] ?? 0)];
}

/// The days the page reads for [month]: the first day of the oldest of its
/// six months to the last day of [month].
({int from, int to}) sixMonthDays(YearMonth month) {
  final oldest = addMonths(month.year, month.month, -5);
  return (from: monthStart(oldest.year, oldest.month), to: monthEnd(month.year, month.month));
}
