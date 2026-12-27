import 'package:app/app/features/shopping_list/views/sharing/invite/duration_label.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names minutes rounded up, and seconds only below one minute', () {
    final translations = AppLocale.de.buildSync();
    const expectations = [
      (Duration(hours: 1), '60 Minuten'),
      (Duration(minutes: 1, seconds: 1), '2 Minuten'),
      (Duration(minutes: 1), '1 Minute'),
      (Duration(seconds: 59, milliseconds: 1), '1 Minute'),
      (Duration(seconds: 59), '59 Sekunden'),
      (Duration(seconds: 1), '1 Sekunde'),
    ];
    for (final (duration, label) in expectations) {
      expect(durationLabel(translations, duration), label);
    }
  });
}
