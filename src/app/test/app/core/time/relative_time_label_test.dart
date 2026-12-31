import 'package:app/app/core/time/relative_time_label.dart';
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

  for (final (locale, time, label) in [
    (AppLocale.de, DateTime(2026, 12, 25, 14, 5), 'heute, 14:05'),
    (AppLocale.de, DateTime(2026, 12, 24, 9, 12), 'gestern, 09:12'),
    (AppLocale.de, DateTime(2026, 12, 23, 14, 5), '23.12.2026, 14:05'),
    (AppLocale.en, DateTime(2026, 12, 25, 14, 5), 'today, 2:05 PM'),
    (AppLocale.en, DateTime(2026, 12, 24, 9, 12), 'yesterday, 9:12 AM'),
    (AppLocale.en, DateTime(2026, 12, 23, 14, 5), 'Dec 23, 2026, 2:05 PM'),
  ]) {
    test('$time reads "$label"', () {
      expect(
        relativeTimeLabel(
          translations[locale]!,
          time.toUtc(),
          now: now.toUtc(),
        ),
        label,
      );
    });
  }
}
