import 'package:sqlite3/sqlite3.dart';

/// Turns the database file at [path] (made with today's schema) back into a
/// schema 3 one, as the app before bill reminders and occasions wrote it: no
/// reminders, no occasion groups, and pockets without a group or a finish
/// time. Its rows are kept. Tests then take it further back as they need.
///
/// The pockets table is built again because SQLite cannot drop a column
/// that points at another table.
void makeSchema3(String path) {
  sqlite3.open(path)
    ..execute('PRAGMA foreign_keys = OFF')
    ..execute('DROP TABLE reminders')
    ..execute(
      'CREATE TABLE "pockets_old" ('
      '"id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"name" TEXT NOT NULL, '
      '"emoji" TEXT NOT NULL, '
      '"sort_order" INTEGER NOT NULL DEFAULT 0, '
      '"is_default" INTEGER NOT NULL DEFAULT 0 CHECK ("is_default" IN (0, 1)), '
      '"created_at" INTEGER NOT NULL)',
    )
    ..execute(
      'INSERT INTO pockets_old (id, name, emoji, sort_order, is_default, created_at) '
      'SELECT id, name, emoji, sort_order, is_default, created_at FROM pockets',
    )
    ..execute('DROP TABLE pockets')
    ..execute('ALTER TABLE pockets_old RENAME TO pockets')
    ..execute('DROP TABLE occasion_groups')
    ..execute('PRAGMA user_version = 3')
    ..dispose();
}
