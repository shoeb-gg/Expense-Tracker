/// Occasions: one-time spending such as a trip or a wedding gift, kept apart
/// from the pockets so it never counts in a pocket's month.
///
/// An occasion is a `Pockets` row with a group (see db.dart), so its expenses
/// are added, moved, shown and deleted exactly like a pocket's. This repo is
/// the only place that lists and edits those rows; `PocketsRepo` lists the
/// real pockets.
library;

import 'package:drift/drift.dart';

import '../core/days.dart';
import 'db.dart';
import 'pockets_repo.dart';

class OccasionsRepo {
  OccasionsRepo(this._db, {required PocketsRepo pockets, Clock clock = const Clock()})
    : _pockets = pockets,
      _clock = clock;

  final AppDatabase _db;
  final PocketsRepo _pockets;
  final Clock _clock;

  $PocketsTable get _t => _db.pockets;
  $OccasionGroupsTable get _g => _db.occasionGroups;

  SimpleSelectStatement<$OccasionGroupsTable, OccasionGroup> _groups() => _db.select(_g)
    ..orderBy([(g) => OrderingTerm.asc(g.sortOrder), (g) => OrderingTerm.asc(g.id)]);

  /// The groups ("Tour", "Gifts") in the order they were made.
  Stream<List<OccasionGroup>> watchGroups() => _groups().watch();

  Future<List<OccasionGroup>> groups() => _groups().get();

  /// The group called [name] (ignoring case), made if there is none yet.
  /// Returns its id.
  Future<int> groupNamed(String name) {
    final wanted = name.trim();
    return _db.transaction(() async {
      final all = await groups();
      for (final g in all) {
        if (g.name.trim().toLowerCase() == wanted.toLowerCase()) return g.id;
      }
      return _db.into(_g).insert(
        OccasionGroupsCompanion.insert(
          name: wanted,
          sortOrder: Value(all.isEmpty ? 0 : all.last.sortOrder + 1),
          createdAt: Value(_clock.now()),
        ),
      );
    });
  }

  SimpleSelectStatement<$PocketsTable, Pocket> _occasions() => _db.select(_t)
    ..where((p) => p.groupId.isNotNull())
    ..orderBy([(p) => OrderingTerm.desc(p.createdAt), (p) => OrderingTerm.desc(p.id)]);

  /// Every occasion, the newest first.
  Stream<List<Pocket>> watchAll() => _occasions().watch();

  Future<List<Pocket>> all() => _occasions().get();

  /// Whether another occasion already uses [name] (ignoring case).
  Future<bool> nameExists(String name, {int? exceptId}) async {
    final key = name.trim().toLowerCase();
    for (final p in await all()) {
      if (p.id != exceptId && p.name.trim().toLowerCase() == key) return true;
    }
    return false;
  }

  /// Adds an occasion (open at once) and returns its id.
  Future<int> add({required String name, required String emoji, required int groupId}) {
    return _db.into(_t).insert(
      PocketsCompanion.insert(
        name: name.trim(),
        emoji: emoji,
        groupId: Value(groupId),
        createdAt: Value(_clock.now()),
      ),
    );
  }

  /// Saves the name, emoji and group of [occasion]. A group that is left
  /// without occasions goes away.
  Future<void> update(Pocket occasion) async {
    await _db.transaction(() async {
      await (_db.update(_t)..where((p) => p.id.equals(occasion.id))).write(
        PocketsCompanion(
          name: Value(occasion.name.trim()),
          emoji: Value(occasion.emoji),
          groupId: Value(occasion.groupId),
        ),
      );
      await _dropEmptyGroups();
    });
  }

  /// The occasion is over: it leaves Home and Add expense, its expenses stay.
  Future<void> finish(int id) async {
    await (_db.update(_t)..where((p) => p.id.equals(id) & p.groupId.isNotNull())).write(
      PocketsCompanion(finishedAt: Value(_clock.now())),
    );
  }

  /// Opens a finished occasion again.
  Future<void> reopen(int id) async {
    await (_db.update(_t)..where((p) => p.id.equals(id))).write(
      const PocketsCompanion(finishedAt: Value(null)),
    );
  }

  /// Deletes an occasion with its expenses and their receipt photos. Returns
  /// how many expenses were deleted.
  Future<int> delete(int id) async {
    final n = await _pockets.delete(id);
    await _dropEmptyGroups();
    return n;
  }

  Future<void> _dropEmptyGroups() async {
    final used = {for (final p in await all()) p.groupId};
    for (final g in await groups()) {
      if (!used.contains(g.id)) {
        await (_db.delete(_g)..where((x) => x.id.equals(g.id))).go();
      }
    }
  }
}
