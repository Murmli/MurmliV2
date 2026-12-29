import 'package:app/app/features/shopping_list/models/time/relative_day.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The day after the start of summer time in Germany, which has 23 hours.
  final now = DateTime(2026, 3, 30, 0, 30);

  for (final (description, time, day) in [
    ('the first minute of the day', DateTime(2026, 3, 30), RelativeDay.today),
    (
      'the last minute of the day before',
      DateTime(2026, 3, 29, 23, 59),
      RelativeDay.yesterday,
    ),
    (
      'the first minute of the day before',
      DateTime(2026, 3, 29),
      RelativeDay.yesterday,
    ),
    (
      'the last minute two days before',
      DateTime(2026, 3, 28, 23, 59),
      RelativeDay.other,
    ),
    ('the next day', DateTime(2026, 3, 31), RelativeDay.other),
  ]) {
    test('$description counts as ${day.name}', () {
      expect(relativeDayOf(time.toUtc(), now: now.toUtc()), day);
    });
  }
}
