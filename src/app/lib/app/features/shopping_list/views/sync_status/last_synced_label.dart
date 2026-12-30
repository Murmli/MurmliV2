import '../../../../../i18n/strings.g.dart';
import '../../models/time/relative_day.dart';

String lastSyncedLabel(
  Translations translations, {
  required DateTime? lastSyncedAt,
  required DateTime now,
}) {
  final texts = translations.shoppingList.syncStatus.lastSynced;
  if (lastSyncedAt == null) {
    return texts.never;
  }
  final localTime = lastSyncedAt.toLocal();
  return switch (relativeDayOf(lastSyncedAt, now: now)) {
    RelativeDay.today => texts.today(time: localTime),
    RelativeDay.yesterday => texts.yesterday(time: localTime),
    RelativeDay.other => texts.otherDay(date: localTime, time: localTime),
  };
}
