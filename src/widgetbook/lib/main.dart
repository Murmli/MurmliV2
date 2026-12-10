import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/addons/app_locale_addon.dart';
import 'package:murmli_widgetbook/addons/catalog_addons.dart';
import 'package:murmli_widgetbook/fonts/load_app_fonts.dart';
import 'package:murmli_widgetbook/main.directories.g.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadAppFonts();
  final translations = await loadTranslations();
  runApp(WidgetbookApp(translations: translations));
}

@widgetbook.App()
class WidgetbookApp extends StatelessWidget {
  const WidgetbookApp({required this.translations, super.key});

  final Map<AppLocale, Translations> translations;

  @override
  Widget build(BuildContext context) => Widgetbook(
    directories: directories,
    initialRoute: '/?path=foundations/tokens/appcolors/surfaces-and-text',
    appBuilder: (context, child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Material(child: child),
    ),
    addons: [
      ViewportAddon(const [
        IosViewports.iPhone13,
        AndroidViewports.samsungGalaxyS20,
        IosViewports.iPhoneSE,
        Viewports.none,
      ]),
      buildCatalogThemeAddon(),
      AppLocaleAddon(translations),
    ],
  );
}
