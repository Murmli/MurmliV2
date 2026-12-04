import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/addons/app_locale_addon.dart';
import 'package:murmli_widgetbook/fonts/load_app_fonts.dart';
import 'package:murmli_widgetbook/main.directories.g.dart';
import 'package:widgetbook/widgetbook.dart';

void main() {
  testWidgets(
    'language addon shows the german tooltip for de and the english tooltip '
    'for en',
    (tester) async {
      final translations = (await tester.runAsync(() async {
        await loadAppFonts();
        return loadTranslations();
      }))!;
      final useCase = WidgetbookRoot(children: directories).leaves
          .whereType<WidgetbookUseCase>()
          .singleWhere(
            (useCase) =>
                useCase.name == 'Default' &&
                useCase.parent?.name == 'RoundIconButton',
          );
      final localeAddon = AppLocaleAddon(translations);

      Future<void> pumpWith(AppLocale locale) => tester.pumpWidget(
        WidgetbookScope(
          state: WidgetbookState(root: WidgetbookRoot(children: const [])),
          child: MaterialApp(
            theme: AppTheme.light,
            home: Material(
              child: Builder(
                builder: (context) => localeAddon.buildUseCase(
                  context,
                  Builder(builder: useCase.builder),
                  locale,
                ),
              ),
            ),
          ),
        ),
      );

      await pumpWith(AppLocale.de);
      expect(find.byTooltip('Einstellungen'), findsOneWidget);
      expect(find.byTooltip('Settings'), findsNothing);

      await pumpWith(AppLocale.en);
      expect(find.byTooltip('Settings'), findsOneWidget);
      expect(find.byTooltip('Einstellungen'), findsNothing);
    },
  );
}
