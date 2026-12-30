import 'package:dart_mappable/dart_mappable.dart';

part 'relative_day.mapper.dart';

@MappableEnum()
enum RelativeDay { today, yesterday, other }

/// The calendar day of [time] as seen from [now], both in local time.
RelativeDay relativeDayOf(DateTime time, {required DateTime now}) =>
    switch (_calendarDayOf(now).difference(_calendarDayOf(time)).inDays) {
      0 => RelativeDay.today,
      1 => RelativeDay.yesterday,
      _ => RelativeDay.other,
    };

/// In UTC, where every day has 24 hours.
DateTime _calendarDayOf(DateTime time) {
  final DateTime(:year, :month, :day) = time.toLocal();
  return DateTime.utc(year, month, day);
}
