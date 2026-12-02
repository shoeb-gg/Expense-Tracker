/// How a month of All expenses is split between the pockets and occasions.
library;

import '../../data/db.dart';

/// A pocket or an occasion, and what was spent in it in the month.
typedef PlaceShare = ({Pocket place, int total});

/// Where the [expenses] of a month went: the pockets that have any, in the
/// user's order, then the occasions that have any, the costliest first
/// (equal ones by name). [places] names every pocket and occasion by id.
List<PlaceShare> placeShares(
  List<Expense> expenses, {
  required List<Pocket> pockets,
  required Map<int, Pocket> places,
}) {
  final totals = <int, int>{};
  for (final e in expenses) {
    totals[e.pocketId] = (totals[e.pocketId] ?? 0) + e.amount;
  }
  final occasions = [
    for (final id in totals.keys)
      if (places[id] case final place? when place.groupId != null) (place: place, total: totals[id]!),
  ]..sort((a, b) {
    final byTotal = b.total.compareTo(a.total);
    return byTotal != 0 ? byTotal : a.place.name.toLowerCase().compareTo(b.place.name.toLowerCase());
  });
  return [
    for (final p in pockets)
      if (totals.containsKey(p.id)) (place: p, total: totals[p.id]!),
    ...occasions,
  ];
}

/// "1 pocket", "2 pockets, 1 occasion", "2 occasions": what [shares] holds.
String placesLine(List<PlaceShare> shares) {
  final occasions = shares.where((s) => s.place.groupId != null).length;
  final pockets = shares.length - occasions;
  return [
    if (pockets > 0) pockets == 1 ? '1 pocket' : '$pockets pockets',
    if (occasions > 0) occasions == 1 ? '1 occasion' : '$occasions occasions',
  ].join(', ');
}
