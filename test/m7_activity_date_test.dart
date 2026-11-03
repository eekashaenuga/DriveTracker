import 'package:drivetracker/core/utilities/formatters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(tzdata.initializeTimeZones);
  for (final monthDay in [(3, 30), (10, 26), (2, 2), (1, 1)]) {
    test(
      'London calendar Today/Yesterday at ${monthDay.$1}/${monthDay.$2}',
      () {
        final old = tz.local;
        final london = tz.getLocation('Europe/London');
        tz.setLocalLocation(london);
        addTearDown(() => tz.setLocalLocation(old));
        final now = tz.TZDateTime(london, 2026, monthDay.$1, monthDay.$2, 12);
        final yesterday = tz.TZDateTime(
          london,
          now.year,
          now.month,
          now.day - 1,
          23,
          45,
        );
        final today = tz.TZDateTime(
          london,
          now.year,
          now.month,
          now.day,
          0,
          15,
        );
        expect(
          DTFormatters.activityDateTime(yesterday, now: now),
          'Yesterday, 11:45 PM',
        );
        expect(
          DTFormatters.activityDateTime(today, now: now),
          'Today, 12:15 AM',
        );
        final midnight = tz.TZDateTime(london, now.year, now.month, now.day);
        final previousMidnight = tz.TZDateTime(
          london,
          now.year,
          now.month,
          now.day - 1,
        );
        if (monthDay.$1 == 3) {
          expect(midnight.difference(previousMidnight).inHours, 23);
        }
        if (monthDay.$1 == 10) {
          expect(midnight.difference(previousMidnight).inHours, 25);
        }
      },
    );
  }
  test('older dates retain compact style, year and 12-hour boundaries', () {
    final now = DateTime(2026, 11, 2, 15);
    expect(
      DTFormatters.activityDateTime(DateTime(2026, 10, 29), now: now),
      '29 Oct',
    );
    expect(
      DTFormatters.activityDateTime(DateTime(2025, 10, 29), now: now),
      '29 Oct 2025',
    );
    expect(
      DTFormatters.activityDateTime(DateTime(2026, 11, 2, 12), now: now),
      'Today, 12:00 PM',
    );
    expect(
      DTFormatters.activityDateTime(DateTime(2026, 11, 2), now: now),
      'Today, 12:00 AM',
    );
  });
}
