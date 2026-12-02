import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/data/expenses_repo.dart';
import 'package:spill_the_bills/data/occasions_repo.dart';
import 'package:spill_the_bills/data/pockets_repo.dart';

/// Ids of the occasions [fillSampleOccasions] makes.
typedef SampleOccasions = ({int cox, int wedding, int sajek, int birthday});

// Seeded category ids (insertion order of the 15 defaults).
const int _snacks = 2;
const int _transport = 3;
const int _shopping = 4;
const int _gifts = 14;
const int _misc = 15;

/// The occasions of the design pictures, with today on 18 Oct 2026:
///
/// * 🏖️ Cox's Bazar, Tour, open: 5 expenses on Oct 16 to 18, 12,400;
/// * 💍 Niece's wedding, Gifts, open: 2 expenses on Oct 10, 5,000;
/// * ⛰️ Sajek Valley, Tour, finished: 9 expenses in Mar 2026, 8,650;
/// * 🎂 Colleague's birthday, Gifts, finished: 1 expense in Aug 2026, 1,500.
///
/// With [open] false only the two finished ones are made. In widget tests
/// call it inside `tester.runAsync`, before the app is pumped.
Future<SampleOccasions> fillSampleOccasions(AppDatabase db, {bool open = true}) async {
  final pockets = PocketsRepo(db);
  OccasionsRepo at(DateTime time) => OccasionsRepo(db, pockets: pockets, clock: Clock.fixed(time));
  final expenses = ExpensesRepo(db);

  final tour = await at(DateTime(2026, 3, 5)).groupNamed('Tour');
  final sajek = await at(DateTime(2026, 3, 5)).add(name: 'Sajek Valley', emoji: '⛰️', groupId: tour);
  await at(DateTime(2026, 3, 20)).finish(sajek);
  final gifts = await at(DateTime(2026, 8, 12)).groupNamed('Gifts');
  final birthday = await at(DateTime(2026, 8, 12)).add(
    name: "Colleague's birthday",
    emoji: '🎂',
    groupId: gifts,
  );
  await at(DateTime(2026, 8, 13)).finish(birthday);
  var wedding = -1;
  var cox = -1;
  if (open) {
    wedding = await at(DateTime(2026, 10, 10)).add(name: "Niece's wedding", emoji: '💍', groupId: gifts);
    cox = await at(DateTime(2026, 10, 16)).add(name: "Cox's Bazar", emoji: '🏖️', groupId: tour);
  }

  var minute = 0;
  ExpenseDraft draft(int place, int day, int categoryId, int whole, String note) => ExpenseDraft(
    pocketId: place,
    categoryId: categoryId,
    amount: whole * 100,
    day: day,
    note: note,
    // Later lines of a day are older, so a day reads in the order written.
    createdAt: localDateTimeOfDay(day, hour: 20, minute: 59 - minute++),
  );

  int mar(int d) => dayOf(2026, 3, d);
  int oct(int d) => dayOf(2026, 10, d);
  await expenses.addAll([
    if (open) ...[
      draft(cox, oct(18), _snacks, 1850, 'Seafood dinner'),
      draft(cox, oct(18), _shopping, 950, 'Shell crafts'),
      draft(cox, oct(17), _gifts, 1200, 'Dried fish for family'),
      draft(cox, oct(16), _transport, 3000, 'Bus tickets'),
      draft(cox, oct(16), _misc, 5400, 'Hotel, 2 nights'),
      draft(wedding, oct(10), _gifts, 4200, 'Gold ring'),
      draft(wedding, oct(10), _shopping, 800, 'Gift wrap and card'),
    ],
    draft(sajek, mar(9), _transport, 900, 'Jeep back'),
    draft(sajek, mar(9), _snacks, 450, 'Breakfast'),
    draft(sajek, mar(8), _misc, 2600, 'Resort'),
    draft(sajek, mar(8), _snacks, 700, 'Bamboo chicken'),
    draft(sajek, mar(8), _shopping, 550, 'Shawl'),
    draft(sajek, mar(7), _transport, 1800, 'Bus and jeep'),
    draft(sajek, mar(7), _snacks, 650, 'Lunch'),
    draft(sajek, mar(7), _misc, 600, 'Entry and guide'),
    draft(sajek, mar(7), _gifts, 400, 'Tea for home'),
    draft(birthday, dayOf(2026, 8, 12), _gifts, 1500, 'Watch'),
  ]);
  return (cox: cox, wedding: wedding, sajek: sajek, birthday: birthday);
}
