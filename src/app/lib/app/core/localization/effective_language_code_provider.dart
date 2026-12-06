import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../i18n/strings.g.dart';

part 'effective_language_code_provider.g.dart';

@Riverpod(keepAlive: true)
String effectiveLanguageCode(Ref ref) {
  final subscription = LocaleSettings.getLocaleStream().listen(
    (_) => ref.invalidateSelf(),
  );
  ref.onDispose(subscription.cancel);
  return LocaleSettings.currentLocale.languageCode;
}
