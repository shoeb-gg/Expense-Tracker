/// Bill reminders without the screens: when a reminder is due, and the words
/// that say so.
library;

import 'dart:math' as math;

import '../../core/days.dart';
import '../../core/format.dart';
import '../../data/db.dart';

/// How often a bill comes. Stored as its index in `Reminders.repeat`.
enum ReminderRepeat { daily, weekly, monthly }

/// The repeat of [r] (an unknown stored value reads as monthly).
ReminderRepeat repeatOf(Reminder r) =>
    r.repeat >= 0 && r.repeat < ReminderRepeat.values.length ? ReminderRepeat.values[r.repeat] : ReminderRepeat.monthly;

/// The first day a bill is due on or after [from].
///
/// Weekly: the next [weekday] (1 Monday to 7 Sunday). Monthly: the next
/// [onDay] of a month (1 to 31); a month with fewer days uses its last day,
/// so "the 31st" is due on February 28.
int firstDueOnOrAfter(int from, ReminderRepeat repeat, {int? weekday, int? onDay}) {
  switch (repeat) {
    case ReminderRepeat.daily:
      return from;
    case ReminderRepeat.weekly:
      final want = (weekday ?? 1).clamp(1, 7);
      return from + (want - weekdayOfDay(from) + 7) % 7;
    case ReminderRepeat.monthly:
      final want = (onDay ?? 1).clamp(1, 31);
      var month = yearMonthOfDay(from);
      while (true) {
        final day = dayOf(month.year, month.month, math.min(want, daysInMonth(month.year, month.month)));
        if (day >= from) return day;
        month = addMonths(month.year, month.month, 1);
      }
  }
}

/// The first due day of [r] on or after [from].
int firstDueOf(Reminder r, int from) =>
    firstDueOnOrAfter(from, repeatOf(r), weekday: r.weekday, onDay: r.monthDay);

/// When [r] is next due once it is dealt with (paid or skipped) on [today]:
/// the first time after both its due day and today. Paying a bill three
/// weeks late does not make last week's turn due at once.
int nextDueAfterDone(Reminder r, int today) => firstDueOf(r, math.max(r.nextDue, today) + 1);

/// The day after [r] was last due before its due day: an expense from then
/// on can be the payment of the bill that is due now.
int paymentsSince(Reminder r) {
  switch (repeatOf(r)) {
    case ReminderRepeat.daily:
      return r.nextDue;
    case ReminderRepeat.weekly:
      return r.nextDue - 6;
    case ReminderRepeat.monthly:
      final due = yearMonthOfDay(r.nextDue);
      final before = addMonths(due.year, due.month, -1);
      final onDay = math.min((r.monthDay ?? 1).clamp(1, 31), daysInMonth(before.year, before.month));
      return dayOf(before.year, before.month, onDay) + 1;
  }
}

/// The expense in [spent] (the bill's category and pocket since
/// [paymentsSince], newest first) that looks like the payment of [r], or
/// null. A bill named after its category ([categoryName]): the newest one.
/// A bill with a name of its own ("Netflix" in Online Subscriptions): one
/// with that name in its title, or of the usual amount.
Expense? paymentAmong(List<Expense> spent, Reminder r, String categoryName) {
  final name = r.name.trim().toLowerCase();
  final whole = name == categoryName.trim().toLowerCase();
  for (final e in spent) {
    if (whole || e.note.toLowerCase().contains(name) || e.amount == r.amount) return e;
  }
  return null;
}

/// Whether [r] is due (and stays due until it is paid or skipped).
bool isDue(Reminder r, int today) => today >= r.nextDue;

/// "1st", "2nd", "3rd", "4th", "11th", "22nd".
String ordinal(int n) {
  final tens = n % 100;
  if (tens >= 11 && tens <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// "Every day", "Every Friday", "Every month on the 18th".
String scheduleLabel(Reminder r) => switch (repeatOf(r)) {
  ReminderRepeat.daily => 'Every day',
  ReminderRepeat.weekly => 'Every ${weekdayNames[(r.weekday ?? 1).clamp(1, 7) - 1]}',
  ReminderRepeat.monthly => 'Every month on the ${ordinal((r.monthDay ?? 1).clamp(1, 31))}',
};

/// "Due today", "1 day late", "3 days late" for a bill that is due.
String dueLabel(Reminder r, int today) {
  final late = today - r.nextDue;
  if (late <= 0) return 'Due today';
  return late == 1 ? '1 day late' : '$late days late';
}

/// When a bill that is not due yet comes next: "Tomorrow", the weekday
/// inside a week ("Fri"), else the date ("Oct 25", "Jan 5, 2027").
String nextLabel(int day, int today) {
  if (day <= today) return 'Today';
  if (day == today + 1) return 'Tomorrow';
  if (day - today < 7) return weekdayShortName(day);
  return sameYear(day, today) ? monthDay(day) : mediumDate(day);
}

/// "9:00 AM" for minutes after midnight.
String timeLabel(int minuteOfDay) => timeOfDay(DateTime(2000, 1, 1, minuteOfDay ~/ 60, minuteOfDay % 60));

/// The usual amount of [r] as the keypad would hold it ("6765", "12.5"), or
/// '' when it has none.
String usualAmountKeys(Reminder r) => r.amount == null ? '' : minorToKeypad(r.amount!);
