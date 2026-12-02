import 'dart:async';

import 'package:spill_the_bills/core/days.dart';
import 'package:spill_the_bills/data/categories_repo.dart';
import 'package:spill_the_bills/data/db.dart';
import 'package:spill_the_bills/data/pockets_repo.dart';
import 'package:spill_the_bills/data/reminders_repo.dart';
import 'package:spill_the_bills/features/reminders/reminder_logic.dart';
import 'package:spill_the_bills/reminders/reminder_notifications.dart';

import 'sample_data.dart';

/// The ids of the reminders [fillSampleReminders] made, by name.
typedef SampleReminders = Map<String, int>;

/// The reminders of the design's pictures, in the default pocket, as they
/// stand on 18 Oct 2026 (a Sunday): Electric Bill due today, Internet Bill
/// 3 days late, and four that are not due yet (Groceries on Friday, Phone on
/// the 25th, House Rent on the 1st, Gym on the 5th).
Future<SampleReminders> fillSampleReminders(AppDatabase db, {bool due = true, bool upcoming = true}) async {
  final repo = RemindersRepo(db, clock: Clock.fixed(DateTime(2026, 10, 18, 10, 18)));
  final pocket = (await PocketsRepo(db).defaultPocket()).id;
  final cats = {for (final c in await CategoriesRepo(db).all()) c.name: c.id};
  final ids = <String, int>{};

  Future<void> monthly(String name, int amount, int onDay) async {
    ids[name] = await repo.add(
      pocketId: pocket,
      categoryId: cats[name]!,
      name: name,
      amount: amount,
      repeat: ReminderRepeat.monthly,
      monthDay: onDay,
      minuteOfDay: 540,
    );
  }

  if (due) {
    await monthly('Electric Bill', 676500, 18);
    await monthly('Internet Bill', 120000, 15);
    // Added "today", so it would first be due in November: it has been
    // waiting since the 15th instead.
    await repo.setNextDue(ids['Internet Bill']!, sampleToday - 3);
  }
  if (upcoming) {
    ids['Groceries'] = await repo.add(
      pocketId: pocket,
      categoryId: cats['Groceries']!,
      name: 'Groceries',
      amount: 250000,
      repeat: ReminderRepeat.weekly,
      weekday: DateTime.friday,
      minuteOfDay: 540,
    );
    await monthly('Phone', 50000, 25);
    await monthly('House Rent', 2280000, 1);
    await monthly('Gym', 150000, 5);
  }
  return ids;
}

/// Stands in for the phone's notifications: remembers what was scheduled and
/// lets a test tap a notification.
class FakeReminderNotifications implements ReminderNotifications {
  FakeReminderNotifications({this.allowed = true, this.launch});

  /// What `requestPermission` answers.
  bool allowed;

  /// The notification that opened the app, if one did.
  ReminderTap? launch;

  /// How often the user was asked to allow notifications.
  int asked = 0;

  /// The plans of the latest `schedule`.
  List<NotificationPlan> scheduled = const [];
  final StreamController<ReminderTap> _taps = StreamController<ReminderTap>.broadcast();

  /// A tap on a notification while the app runs.
  void tap(int reminderId, ReminderTapAction action) => _taps.add(ReminderTap(reminderId, action));

  /// The titles scheduled, in order.
  List<String> get titles => [for (final p in scheduled) p.title];

  @override
  Future<bool> requestPermission() async {
    asked++;
    return allowed;
  }

  @override
  Future<void> schedule(List<NotificationPlan> plans) async => scheduled = plans;

  @override
  Future<ReminderTap?> launchTap() async => launch;

  @override
  Stream<ReminderTap> get taps => _taps.stream;
}
