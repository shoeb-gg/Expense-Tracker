/// The words of an occasion: when it was, and what its page says under the
/// total.
library;

import '../../core/days.dart';
import '../../core/format.dart';
import '../../data/db.dart';

/// The emojis a new occasion starts with, in the order they are tried: the
/// first one no open occasion uses.
const List<String> occasionStartEmojis = ['🏖️', '🎁', '🎉', '✈️', '💍', '🎂'];

/// The emoji a new occasion starts with.
String firstOccasionEmoji(Iterable<String> used) {
  final taken = used.toSet();
  for (final e in occasionStartEmojis) {
    if (!taken.contains(e)) return e;
  }
  return occasionStartEmojis.first;
}

/// The groups a first occasion can choose from before the user has made any.
const List<String> starterOccasionGroups = ['Tour', 'Gifts'];

/// The longest name of an occasion, and of a group.
const int occasionNameMaxLength = 40;
const int occasionGroupMaxLength = 24;

/// The quiet line of an open occasion on Home and in the pocket panel:
/// "Tour · 12,400 so far", or "Tour · nothing spent yet". With [mask] (Home's
/// eye is closed) that stands in for the amount.
String occasionSoFar({required String group, required int total, required AmountFormat format, String? mask}) {
  final spent = mask != null
      ? '$mask so far'
      : total == 0
      ? 'nothing spent yet'
      : '${format.format(total)} so far';
  return group.isEmpty ? '${spent[0].toUpperCase()}${spent.substring(1)}' : '$group · $spent';
}

/// The quiet line of a group in the pocket panel: "1 open · nothing spent
/// yet", "2 open · 13,000 so far" (what its open occasions cost together).
String occasionGroupSoFar({required int open, required int total, required AmountFormat format, String? mask}) =>
    occasionSoFar(group: '$open open', total: total, format: format, mask: mask);

/// A group of occasions and its open ones (the newest first).
typedef GroupWithOpen = ({OccasionGroup group, List<Pocket> open});

/// The groups that have an open occasion, in the order of [groups] (the order
/// they were made), each with its occasions from [open] (the newest first, as
/// given). An occasion whose group is not in [groups] (still loading) is left
/// out.
List<GroupWithOpen> groupsWithOpen(List<OccasionGroup> groups, List<Pocket> open) => [
  for (final g in groups)
    if ([
          for (final o in open)
            if (o.groupId == g.id) o,
        ]
        case final mine when mine.isNotEmpty)
      (group: g, open: mine),
];

/// A group whose occasions are all finished, with those occasions (the
/// newest first).
typedef FinishedGroup = ({OccasionGroup group, List<Pocket> occasions});

/// Up to [limit] groups whose occasions are all finished, the one finished
/// last first (by its occasion finished last), each with its occasions from
/// [occasions] (every occasion, the newest first, as given). A group with an
/// open occasion is left out: [groupsWithOpen] lists it.
List<FinishedGroup> latestFinishedGroups(List<OccasionGroup> groups, List<Pocket> occasions, {int limit = 2}) {
  final found = <({FinishedGroup entry, DateTime last})>[];
  for (final g in groups) {
    final mine = [
      for (final o in occasions)
        if (o.groupId == g.id) o,
    ];
    if (mine.isEmpty || mine.any((o) => o.finishedAt == null)) continue;
    final last = mine.map((o) => o.finishedAt!).reduce((a, b) => a.isAfter(b) ? a : b);
    found.add((entry: (group: g, occasions: mine), last: last));
  }
  found.sort((a, b) => b.last.compareTo(a.last));
  return [for (final f in found.take(limit)) f.entry];
}

/// The quiet line of a finished group in the pocket panel: "Finished ·
/// 50,030 in all", or "Finished · nothing spent". With [mask] (Home's eye
/// is closed) that stands in for the amount.
String occasionGroupFinished({required int total, required AmountFormat format, String? mask}) {
  final spent = mask != null
      ? '$mask in all'
      : total == 0
      ? 'nothing spent'
      : '${format.format(total)} in all';
  return 'Finished · $spent';
}

/// "1 category", "3 categories".
String categoryCount(int n) => n == 1 ? '1 category' : '$n categories';

/// When the expenses of an occasion were, from its [first] and [last] day
/// with an expense (null when it has none):
///
/// * this month: "Oct 16 to 18", "Sep 28 to Oct 3"; on one day "Oct 10",
///   or "Since Oct 10" while it is [open];
/// * an earlier month: "Mar 2026", "Mar to Apr 2026", "Dec 2025 to Jan 2026";
/// * no expenses: "Nothing spent yet" while open, else "No expenses".
String occasionWhen({required int? first, required int? last, required int today, required bool open}) {
  if (first == null || last == null) return open ? 'Nothing spent yet' : 'No expenses';
  final a = dateOfDay(first);
  final b = dateOfDay(last);
  final now = dateOfDay(today);
  final recent = b.year == now.year && b.month == now.month;
  if (recent) {
    if (first == last) return open ? 'Since ${monthDay(first)}' : monthDay(first);
    if (a.year == b.year && a.month == b.month) return '${monthDay(first)} to ${b.day}';
    return '${monthDay(first)} to ${monthDay(last)}';
  }
  if (a.year == b.year && a.month == b.month) return shortMonthYear(b.year, b.month);
  if (a.year == b.year) return '${monthShortName(a.month)} to ${shortMonthYear(b.year, b.month)}';
  return '${shortMonthYear(a.year, a.month)} to ${shortMonthYear(b.year, b.month)}';
}

/// The line under the total on an occasion's page: "Open · Oct 16 to 18 ·
/// 5 expenses", "Finished · Mar 2026 · 9 expenses", "Open · started today".
String occasionStatusLine({
  required Pocket occasion,
  required int? first,
  required int? last,
  required int count,
  required int today,
  required AmountFormat format,
}) {
  final open = occasion.finishedAt == null;
  final state = open ? 'Open' : 'Finished';
  if (first == null || last == null || count == 0) {
    if (!open) return '$state · no expenses';
    final started = dayFromDate(occasion.createdAt);
    return started >= today ? '$state · started today' : '$state · started ${monthDay(started)}';
  }
  final when = occasionWhen(first: first, last: last, today: today, open: open);
  // Mid-line, "Since" reads better small.
  return '$state · ${when.replaceFirst('Since', 'since')} · ${expenseCount(count, format)}';
}
