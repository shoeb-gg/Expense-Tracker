import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/core/format.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/features/budgets/budget_logic.dart';
import 'package:spill_the_bills/state/budgets.dart';

/// The words and numbers of a category's budget page.
void main() {
  const fmt = AmountFormat();
  final today = dayOf(2026, 10, 18);
  const october = (year: 2026, month: 10);
  const september = (year: 2026, month: 9);
  const november = (year: 2026, month: 11);

  Expense spent(int id, int year, int month, int day, int minor) => Expense(
    id: id,
    pocketId: 1,
    categoryId: 2,
    amount: minor,
    note: '',
    day: dayOf(year, month, day),
    createdAt: DateTime(year, month, day),
    updatedAt: DateTime(year, month, day),
  );

  test('a month is before, at or after the month of today', () {
    expect(monthTimeOf(october, today), MonthTime.current);
    expect(monthTimeOf(september, today), MonthTime.past);
    expect(monthTimeOf(november, today), MonthTime.future);
    expect(monthTimeOf((year: 2025, month: 12), today), MonthTime.past);
    expect(monthTimeOf((year: 2027, month: 1), today), MonthTime.future);
    expect(monthTimeOf(october, dayOf(2026, 10, 31)), MonthTime.current);
  });

  test('the status speaks of the month as it is: going on, over, still to come', () {
    expect(
      [for (final l in BudgetLevel.values) budgetStatusLabel(l, MonthTime.current)],
      ['On track', 'Nearly used', 'Over budget'],
    );
    expect(
      [for (final l in BudgetLevel.values) budgetStatusLabel(l, MonthTime.past)],
      ['Stayed within', 'Just within', 'Went over'],
    );
    // A month still to come is not started, unless its expenses are over
    // the budget already.
    expect(
      [for (final l in BudgetLevel.values) budgetStatusLabel(l, MonthTime.future)],
      ['Not started', 'Not started', 'Over budget'],
    );
  });

  test('the percent used: down while within, so 100% is all of it; up once over, never 100%', () {
    expect(budgetPercent(0, 600000), 0);
    expect(budgetPercent(277000, 600000), 46);
    expect(budgetPercent(599999, 600000), 99);
    expect(budgetPercent(600000, 600000), 100);
    expect(budgetPercent(600001, 600000), 101);
    expect(budgetPercent(717500, 600000), 120);
    expect(budgetPercent(1200000, 600000), 200);
  });

  test("the month card's line", () {
    expect(budgetUsedLine(spent: 277000, budget: 600000, format: fmt), 'of 6,000 · 46% used');
    expect(budgetUsedLine(spent: 717500, budget: 600000, format: fmt), 'of 6,000 · 120% used');
    expect(
      budgetUsedLine(spent: 0, budget: 1000000, format: const AmountFormat(style: NumberStyle.lakh)),
      'of 10,000 · 0% used',
    );
    expect(dayCount(1), '1 day');
    expect(dayCount(14), '14 days');
  });

  group('the big figure', () {
    BudgetFigure figure(int spent, YearMonth month, {int? on}) =>
        budgetFigure(spent: spent, budget: 600000, month: month, today: on ?? today, format: fmt);

    test('this month, within: what is left, and about how much a day keeps within it', () {
      // 3,230 left for the 14 days from the 18th to the 31st: 230.71 a day.
      expect(figure(277000, october), (amount: '3,230', word: 'left', note: '14 days to go · about 230 a day'));
      expect(figure(277000, october, on: dayOf(2026, 10, 31)), (
        amount: '3,230',
        word: 'left',
        note: '1 day to go · about 3,230 a day',
      ));
    });

    test('this month, all of it used', () {
      expect(figure(600000, october), (amount: '0', word: 'left', note: '14 days to go · all of it used'));
    });

    test('this month, over: by how much, and how much a day was spent so far', () {
      // 7,180 in the 18 days so far: 398.89 a day.
      expect(figure(718000, october), (amount: '1,180', word: 'over', note: '14 days to go · 398 spent a day'));
    });

    test('an earlier month: left over or over, and about how much a day was spent', () {
      // September has 30 days: 7,175 is 239.17 a day; 5,000 is 166.67.
      expect(figure(717500, september), (amount: '1,175', word: 'over', note: 'Spent about 239 a day'));
      expect(figure(500000, september), (amount: '1,000', word: 'left over', note: 'Spent about 166 a day'));
      expect(figure(0, september), (amount: '6,000', word: 'left over', note: 'Nothing spent'));
    });

    test('a month still to come: the whole budget, and the day it starts', () {
      expect(figure(0, november), (amount: '6,000', word: 'to spend', note: 'Starts November 1'));
    });

    test('a month still to come that already has expenses: what is left of it, or by how much it is over', () {
      // Review of 2026-12-03: it said "6,000 to spend" with 1,200 already spent.
      expect(figure(120000, november), (amount: '4,800', word: 'left', note: 'Starts November 1'));
      expect(figure(650000, november), (amount: '500', word: 'over', note: 'Starts November 1'));
    });

    test('cents show as the amounts do; the amount a day is whole', () {
      expect(figure(277050, october).amount, '3,229.50');
      expect(figure(277050, october).note, '14 days to go · about 230 a day');
    });
  });

  test('the six months up to the month shown, oldest first, across a new year', () {
    final months = lastSixMonths(
      (year: 2027, month: 2),
      [
        spent(1, 2027, 3, 1, 9900), // after the month shown: not counted
        spent(2, 2027, 2, 14, 1000),
        spent(3, 2026, 12, 31, 2000),
        spent(4, 2026, 12, 1, 3000),
        spent(5, 2026, 9, 1, 4000),
        spent(6, 2026, 8, 31, 9900), // before the six months: not counted
      ],
    );
    expect(months, [
      (month: (year: 2026, month: 9), spent: 4000),
      (month: (year: 2026, month: 10), spent: 0),
      (month: (year: 2026, month: 11), spent: 0),
      (month: (year: 2026, month: 12), spent: 5000),
      (month: (year: 2027, month: 1), spent: 0),
      (month: (year: 2027, month: 2), spent: 1000),
    ]);
  });

  test('the days read for a month: the first day of the oldest of its six months to its last day', () {
    final days = sixMonthDays((year: 2027, month: 2));
    expect(days.from, dayOf(2026, 9, 1));
    expect(days.to, dayOf(2027, 2, 28));
  });
}
