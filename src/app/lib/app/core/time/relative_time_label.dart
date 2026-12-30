import '../../../i18n/strings.g.dart';
import 'relative_day.dart';

String relativeTimeLabel(
  Translations translations,
  DateTime time, {
  required DateTime now,
}) {
  final texts = translations.relativeTime;
  final localTime = time.toLocal();
  return switch (relativeDayOf(time, now: now)) {
    RelativeDay.today => texts.today(time: localTime),
    RelativeDay.yesterday => texts.yesterday(time: localTime),
    RelativeDay.other => texts.otherDay(date: localTime, time: localTime),
  };
}
