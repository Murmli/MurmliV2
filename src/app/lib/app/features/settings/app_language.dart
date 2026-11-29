import '../../../i18n/strings.g.dart';

enum AppLanguage {
  system,
  german,
  english;

  static AppLanguage? fromKey(String key) => values.asNameMap()[key];

  /// The key in the settings of the account, see `account/settings.json` in
  /// the sync cases.
  String get key => name;

  Future<void> apply() async {
    switch (this) {
      case AppLanguage.system:
        await LocaleSettings.useDeviceLocale();
      case AppLanguage.german:
        await LocaleSettings.setLocale(AppLocale.de);
      case AppLanguage.english:
        await LocaleSettings.setLocale(AppLocale.en);
    }
  }
}
