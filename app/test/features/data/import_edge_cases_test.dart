import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/data/categories_repo.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/data/expenses_repo.dart';
import 'package:spill_the_bills/data/pockets_repo.dart';
import 'package:spill_the_bills/features/data/export_screen.dart';
import 'package:spill_the_bills/features/data/import_logic.dart';
import 'package:spill_the_bills/features/data/import_table.dart';

import '../../support/test_db.dart';

/// Files from other apps and spreadsheets, as people really have them
/// (review of 2026-12-03).
void main() {
  group('amounts', () {
    int? dot(String s) => parseAmountText(s, decimalMark: '.');
    int? comma(String s) => parseAmountText(s, decimalMark: ',');

    test('a leading decimal point is a decimal point, not 100 times more', () {
      expect(dot('.50'), 50);
      expect(dot(r'$.99'), 99);
      expect(comma(',50'), 50);
    });

    test('the dot of "Tk." and "Rs." is still not a decimal point', () {
      expect(dot('Tk.50'), 5000);
      expect(dot('Tk. 1,250.00'), 125000);
      expect(dot('Rs.45.50'), 4550);
      expect(dot('1,250 Tk.'), 125000);
      expect(dot('(45.50)'), 4550);
    });
  });

  group('dates', () {
    int? read(String s) => parseDateText(s, DateOrder.dayFirst);

    test('a two-digit year far ahead is last century', () {
      expect(read('15/06/98'), dayOf(1998, 6, 15));
      expect(read('31/12/99'), dayOf(1999, 12, 31));
      expect(read('01/02/25'), dayOf(2025, 2, 1));
      expect(read('18-Oct-26'), dayOf(2026, 10, 18));
      expect(read('18-Oct-97'), dayOf(1997, 10, 18));
    });

    test('a time of day before or after a written date is not the day or year', () {
      expect(read('10:15 18 Oct 2026'), dayOf(2026, 10, 18));
      expect(read('18 Oct 2026 10:15 PM'), dayOf(2026, 10, 18));
      expect(read('10:15 18/10/2026'), dayOf(2026, 10, 18));
      expect(read('18 Oct, 10:15'), isNull, reason: 'no year: not a guess');
    });

    test('ordinal days', () {
      expect(read('October 18th, 2026'), dayOf(2026, 10, 18));
      expect(read('1st March 2025'), dayOf(2025, 3, 1));
      expect(read('Mar 2nd 2025'), dayOf(2025, 3, 2));
      expect(read('23rd Jan 2025'), dayOf(2025, 1, 23));
    });
  });

  group('files', () {
    Uint8List csv(String text) => Uint8List.fromList(utf8.encode(text));

    test('a file without a header row keeps its first expense', () {
      final t = readImportTable('a.csv', csv('Oct 18 2026,Tk 500,Food\nOct 17 2026,Tk 200,Food\n'));
      expect(t.rows, hasLength(2));
      expect(t.headers, ['Column A', 'Column B', 'Column C']);
    });

    test('a header row is still a header row', () {
      final t = readImportTable('a.csv', csv('Date,Amount,Category\nOct 18 2026,Tk 500,Food\n'));
      expect(t.headers, ['Date', 'Amount', 'Category']);
      expect(t.rows, hasLength(1));
    });

    test("Excel's Windows CSV (not UTF-8) keeps its accents", () {
      // "Date,Category\n2026-10-18,Café" in Windows-1252.
      final bytes = Uint8List.fromList([...ascii.encode('Date,Category\n2026-10-18,Caf'), 0xE9, ...ascii.encode('\n')]);
      final t = readImportTable('a.csv', bytes);
      expect(t.rows.single.cell(1).text, 'Café');
    });

    test('a UTF-16 file with its byte-order mark', () {
      const text = 'Date,Category\n2026-10-18,Café\n';
      final units = text.codeUnits;
      final bytes = Uint8List.fromList([
        0xFF,
        0xFE,
        for (final u in units) ...[u & 0xFF, u >> 8],
      ]);
      final t = readImportTable('a.csv', bytes);
      expect(t.headers, ['Date', 'Category']);
      expect(t.rows.single.cell(1).text, 'Café');
    });
  });

  group('expenses already in the app', () {
    late AppDatabase db;
    late ExpensesRepo expenses;
    late CategoriesRepo categories;
    late int personal;
    late int snacks;

    setUp(() async {
      db = openTestDatabase();
      expenses = ExpensesRepo(db);
      categories = CategoriesRepo(db);
      personal = (await PocketsRepo(db).defaultPocket()).id;
      snacks = (await categories.findByName('Snacks'))!.id;
    });
    tearDown(() => db.close());

    Future<ImportPlan> plan(String text) => planImport(
      table: readImportTable('a.csv', Uint8List.fromList(utf8.encode(text))),
      settings: const ImportSettings(
        mapping: {ImportField.date: 0, ImportField.amount: 1, ImportField.category: 2, ImportField.title: 3},
        order: DateOrder.dayFirst,
        decimalMark: '.',
      ),
      pocketId: personal,
      categories: categories,
      expenses: expenses,
    );

    test('a title with two spaces in a row is the same expense when it comes back', () async {
      await expenses.add(
        pocketId: personal,
        categoryId: snacks,
        amount: 5000,
        day: dayOf(2026, 10, 18),
        note: 'Lunch  with Sam',
      );
      final p = await plan('Date,Amount,Category,Title\n2026-10-18,50,Snacks,Lunch  with Sam\n');
      expect((p.toAdd.length, p.skipped), (0, 1));
    });

    test('two equal expenses in the file and one in the app: the second is added', () async {
      await expenses.add(pocketId: personal, categoryId: snacks, amount: 5000, day: dayOf(2026, 10, 18), note: 'Bus');
      final p = await plan('Date,Amount,Category,Title\n2026-10-18,50,Snacks,Bus\n2026-10-18,50,Snacks,Bus\n');
      expect((p.toAdd.length, p.skipped), (1, 1));
    });

    test('an import that fails leaves no new categories behind', () async {
      final p = await plan('Date,Amount,Category,Title\n2026-10-18,50,Pets,Food\n');
      expect(p.newCategories, ['Pets']);
      await expectLater(
        applyImport(plan: p, pocketId: 999, categories: categories, expenses: expenses),
        throwsA(anything),
      );
      expect(await categories.findByName('Pets'), isNull);
    });
  });

  group('export ranges', () {
    final today = dayOf(2026, 10, 18);

    test('this month and this year reach the last expense still to come in them', () {
      const none = (first: null, last: null);
      expect(exportRange(ExportPreset.month, today, none), (from: dayOf(2026, 10, 1), to: today));
      final soon = (first: dayOf(2025, 1, 4), last: dayOf(2026, 10, 25));
      expect(exportRange(ExportPreset.month, today, soon), (from: dayOf(2026, 10, 1), to: dayOf(2026, 10, 25)));
      expect(exportRange(ExportPreset.year, today, soon), (from: dayOf(2026, 1, 1), to: dayOf(2026, 10, 25)));
      final later = (first: dayOf(2025, 1, 4), last: dayOf(2027, 2, 1));
      expect(exportRange(ExportPreset.month, today, later).to, dayOf(2026, 10, 31));
      expect(exportRange(ExportPreset.year, today, later).to, dayOf(2026, 12, 31));
      expect(exportRange(ExportPreset.all, today, later), (from: dayOf(2025, 1, 4), to: dayOf(2027, 2, 1)));
    });
  });
}
