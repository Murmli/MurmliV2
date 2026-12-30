import '../../../../../i18n/strings.g.dart';
import '../../models/sync_status/sync_status.dart';

({String title, String hint}) syncStatusText(
  Translations translations,
  SyncStatus status,
) {
  final texts = translations.shoppingList.syncStatus;
  return switch (status) {
    SyncStatus.synced => (title: texts.synced.title, hint: texts.synced.hint),
    SyncStatus.syncing => (
      title: texts.syncing.title,
      hint: texts.syncing.hint,
    ),
    SyncStatus.waiting => (
      title: texts.waiting.title,
      hint: texts.waiting.hint,
    ),
    SyncStatus.offline => (
      title: texts.offline.title,
      hint: texts.offline.hint,
    ),
    SyncStatus.failing => (
      title: texts.failing.title,
      hint: texts.failing.hint,
    ),
    SyncStatus.postponed => (
      title: texts.failing.title,
      hint: texts.postponed.hint,
    ),
  };
}
