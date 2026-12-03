import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/data/expenses_repo.dart';
import 'package:spill_the_bills/state/occasions.dart';
import 'package:spill_the_bills/state/providers.dart';

import '../support/test_db.dart';

/// All-time totals count every day there is, before 1970 too (day numbers
/// below zero; import takes years from 1900).
void main() {
  test('an expense from 1965 counts in its place total', () async {
    final db = openTestDatabase();
    addTearDown(db.close);
    final repo = ExpensesRepo(db);
    await repo.add(pocketId: 1, categoryId: 1, amount: 5000, day: dayOf(1965, 6, 1));
    await repo.add(pocketId: 1, categoryId: 1, amount: 2000, day: dayOf(2026, 10, 1));
    final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
    addTearDown(container.dispose);
    final sub = container.listen(placeTotalsProvider, (_, _) {});
    addTearDown(sub.close);
    expect(await container.read(placeTotalsProvider.future), {1: 7000});
  });
}
