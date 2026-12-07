import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/package_asset_bundle.dart';
import 'package:widgetbook/widgetbook.dart';

final catalogThemes = [
  WidgetbookTheme(name: 'Light', data: AppTheme.light),
  WidgetbookTheme(name: 'Dark', data: AppTheme.dark),
];

final _appAssetBundle = PackageAssetBundle('app');

ThemeAddon<ThemeData> buildCatalogThemeAddon() => ThemeAddon<ThemeData>(
  themes: catalogThemes,
  themeBuilder: (context, theme, child) => DefaultAssetBundle(
    bundle: _appAssetBundle,
    child: Theme(
      data: theme,
      child: ColoredBox(
        color: theme.scaffoldBackgroundColor,
        child: DefaultTextStyle(
          style: theme.textTheme.bodyMedium!,
          child: child,
        ),
      ),
    ),
  ),
);
