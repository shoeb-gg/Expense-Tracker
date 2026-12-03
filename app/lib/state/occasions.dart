/// Occasions (see data/occasions_repo.dart): the lists the screens watch.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db.dart';
import '../data/occasions_repo.dart';
import 'providers.dart';

final occasionsRepoProvider = Provider<OccasionsRepo>(
  (ref) => OccasionsRepo(
    ref.watch(databaseProvider),
    pockets: ref.watch(pocketsRepoProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// The groups ("Tour", "Gifts") in the order they were made.
final occasionGroupsProvider = StreamProvider<List<OccasionGroup>>(
  (ref) => ref.watch(occasionsRepoProvider).watchGroups(),
);

/// Every occasion, the newest first.
final occasionsProvider = StreamProvider<List<Pocket>>(
  (ref) => ref.watch(occasionsRepoProvider).watchAll(),
);

/// The occasions that are open (not finished), the newest first.
final openOccasionsProvider = Provider<List<Pocket>>((ref) {
  return [
    for (final o in ref.watch(occasionsProvider).value ?? const <Pocket>[])
      if (o.finishedAt == null) o,
  ];
});

/// One occasion by id (null once deleted, or while loading).
final occasionProvider = Provider.family<Pocket?, int>((ref, id) {
  for (final o in ref.watch(occasionsProvider).value ?? const <Pocket>[]) {
    if (o.id == id) return o;
  }
  return null;
});

/// All-time total of every pocket and occasion: id -> minor units (a place
/// without expenses is missing). Days before 1970 count too (they are below
/// zero).
final placeTotalsProvider = StreamProvider.autoDispose<Map<int, int>>(
  (ref) => ref
      .watch(expensesRepoProvider)
      .watchPocketTotals(-(1 << 30), 1 << 30),
);

/// First and last day with an expense, by pocket or occasion id (a place
/// without expenses is missing).
final placeSpansProvider = StreamProvider.autoDispose<Map<int, DaySpan>>(
  (ref) => ref.watch(expensesRepoProvider).watchDaySpans(),
);

/// "Tour" for the group of [occasion]; '' while the groups load.
String occasionGroupName(List<OccasionGroup> groups, Pocket occasion) {
  for (final g in groups) {
    if (g.id == occasion.groupId) return g.name;
  }
  return '';
}
