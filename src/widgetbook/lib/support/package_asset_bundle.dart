import 'package:flutter/services.dart';

class PackageAssetBundle extends CachingAssetBundle {
  PackageAssetBundle(this.package);

  final String package;

  static const _packagesPrefix = 'packages/';

  // Image.asset reads the manifest of the whole bundle to pick its variants.
  static const _rootManifestKeys = {
    'AssetManifest.bin',
    'AssetManifest.bin.json',
  };

  @override
  Future<ByteData> load(String key) => rootBundle.load(
    key.startsWith(_packagesPrefix) || _rootManifestKeys.contains(key)
        ? key
        : '$_packagesPrefix$package/$key',
  );
}
