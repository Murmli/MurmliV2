import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/addons/app_locale_addon.dart';
import 'package:murmli_widgetbook/addons/catalog_addons.dart';
import 'package:murmli_widgetbook/fonts/load_app_fonts.dart';
import 'package:murmli_widgetbook/main.directories.g.dart';
import 'package:widgetbook/widgetbook.dart';

void main() {
  testWidgets('every use case builds in every theme, language and width', (
    tester,
  ) async {
    final translations = (await tester.runAsync(() async {
      await loadAppFonts();
      return loadTranslations();
    }))!;
    final useCases = WidgetbookRoot(children: directories).leaves
        .whereType<WidgetbookUseCase>()
        .toList();
    expect(useCases, isNotEmpty);
    final themeAddon = buildCatalogThemeAddon();
    final localeAddon = AppLocaleAddon(translations);
    addTearDown(tester.view.reset);

    for (final narrow in [false, true]) {
      if (narrow) {
        tester.view
          ..physicalSize = const Size(320, 640)
          ..devicePixelRatio = 1;
      }
      for (final useCase in useCases) {
        for (final theme in catalogThemes) {
          for (final locale in AppLocale.values) {
            await tester.pumpWidget(
              WidgetbookScope(
                state: WidgetbookState(
                  root: WidgetbookRoot(children: const []),
                ),
                child: MaterialApp(
                  home: Material(
                    child: Builder(
                      builder: (context) => themeAddon.buildUseCase(
                        context,
                        Builder(
                          builder: (context) => localeAddon.buildUseCase(
                            context,
                            Builder(builder: useCase.builder),
                            locale,
                          ),
                        ),
                        theme,
                      ),
                    ),
                  ),
                ),
              ),
            );
            expect(
              tester.takeException(),
              isNull,
              reason:
                  '${useCase.name} in ${theme.name}, ${locale.languageCode}, '
                  'width ${narrow ? 320 : "default"}',
            );
          }
        }
      }
    }
  });
}
