import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';

Future<Map<AppLocale, Translations>> loadTranslations() async => {
  for (final locale in AppLocale.values) locale: await locale.build(),
};

class AppLocaleAddon extends WidgetbookAddon<AppLocale> {
  AppLocaleAddon(this.translations) : super(name: 'Language');

  final Map<AppLocale, Translations> translations;

  @override
  List<Field> get fields => [
    ObjectDropdownField<AppLocale>(
      name: 'name',
      values: AppLocale.values,
      initialValue: AppLocale.de,
      labelBuilder: (locale) => locale.languageCode,
    ),
  ];

  @override
  AppLocale valueFromQueryGroup(Map<String, String> group) =>
      valueOf('name', group)!;

  @override
  Widget buildUseCase(BuildContext context, Widget child, AppLocale setting) =>
      InheritedLocaleData<AppLocale, Translations>(
        translations: translations[setting]!,
        child: Localizations.override(
          context: context,
          locale: setting.flutterLocale,
          delegates: GlobalMaterialLocalizations.delegates,
          child: child,
        ),
      );
}
