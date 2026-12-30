import 'package:app/app/features/shopping_list/views/sync_status/last_synced_label.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  final now = DateTime(2026, 12, 25, 18);
  late Map<AppLocale, Translations> translations;

  setUpAll(() async {
    translations = {
      for (final locale in AppLocale.values) locale: await locale.build(),
    };
    for (final locale in AppLocale.values) {
      await initializeDateFormatting(locale.languageCode);
    }
  });

  for (final (locale, lastSyncedAt, label) in [
    (AppLocale.de, DateTime(2026, 12, 25, 14, 5), 'heute, 14:05'),
    (AppLocale.de, DateTime(2026, 12, 24, 9, 12), 'gestern, 09:12'),
    (AppLocale.de, DateTime(2026, 12, 23, 14, 5), '23.12.2026, 14:05'),
    (AppLocale.de, null, 'Noch nicht'),
    (AppLocale.en, DateTime(2026, 12, 25, 14, 5), 'today, 2:05 PM'),
    (AppLocale.en, DateTime(2026, 12, 24, 9, 12), 'yesterday, 9:12 AM'),
    (AppLocale.en, DateTime(2026, 12, 23, 14, 5), 'Dec 23, 2026, 2:05 PM'),
    (AppLocale.en, null, 'Not yet'),
  ]) {
    test('the last sync at $lastSyncedAt reads "$label"', () {
      expect(
        lastSyncedLabel(
          translations[locale]!,
          lastSyncedAt: lastSyncedAt?.toUtc(),
          now: now.toUtc(),
        ),
        label,
      );
    });
  }
}
