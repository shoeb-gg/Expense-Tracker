import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as full;
import 'package:timezone/data/latest_10y.dart' as small;
import 'package:timezone/timezone.dart' as tz;

/// Bill reminders are set at local times, which needs a table of the world's
/// time zones. The app ships the small one (the years around now, a quarter
/// of the size of the full table).
void main() {
  test('the small time zone table gives every zone the same local time as the full one, two years ahead', () {
    final start = DateTime.now().toUtc();
    final instants = [
      for (var hours = 0; hours <= 2 * 366 * 24; hours += 6) start.add(Duration(hours: hours)).millisecondsSinceEpoch,
    ];
    Map<String, List<int>> offsets() => {
      for (final location in tz.timeZoneDatabase.locations.values)
        location.name: [for (final at in instants) location.timeZone(at).offset.inSeconds],
    };

    full.initializeTimeZones();
    final wanted = offsets();
    small.initializeTimeZones();
    final got = offsets();

    expect(wanted.length, greaterThan(300));
    expect(got.keys.toSet(), wanted.keys.toSet(), reason: 'the same zones');
    for (final name in wanted.keys) {
      expect(got[name], wanted[name], reason: name);
    }
  });
}
