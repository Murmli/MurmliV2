import 'package:app/app/core/localization/effective_language_code_provider.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/preferences.dart';
import '../../../helpers/provider_container.dart';

void main() {
  tearDown(() => LocaleSettings.setLocale(AppLocale.de));

  test(
    'reads the language code of the active locale on the first read',
    () async {
      await LocaleSettings.setLocale(AppLocale.en);
      final container = createContainer(await createPreferences());

      expect(container.read(effectiveLanguageCodeProvider), 'en');
    },
  );

  test('follows a change of the locale', () async {
    await LocaleSettings.setLocale(AppLocale.de);
    final container = createContainer(await createPreferences());
    container.listen(effectiveLanguageCodeProvider, (_, _) {});
    expect(container.read(effectiveLanguageCodeProvider), 'de');

    await LocaleSettings.setLocale(AppLocale.en);
    await pumpEventQueue();

    expect(container.read(effectiveLanguageCodeProvider), 'en');
  });
}
