import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_appearance.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:murmli_widgetbook/support/package_asset_bundle.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PackageAssetBundle', () {
    final bundle = PackageAssetBundle('app');

    test('loads every category icon of the app package', () async {
      for (final category in MarketCategory.values) {
        final data = await bundle.load(category.iconAsset);

        expect(data.lengthInBytes, greaterThan(0), reason: category.key);
      }
    });

    test('keeps a key that already carries the package path', () async {
      final data = await bundle.load(
        'packages/app/${MarketCategory.dairy.iconAsset}',
      );

      expect(data.lengthInBytes, greaterThan(0));
    });

    test('reads the asset manifest of the root bundle', () async {
      final manifest = await AssetManifest.loadFromAssetBundle(bundle);

      expect(
        manifest.listAssets(),
        contains('packages/app/assets/images/google_logo.png'),
      );
    });
  });
}
