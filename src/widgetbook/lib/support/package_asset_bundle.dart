import 'package:flutter/services.dart';

class PackageAssetBundle extends CachingAssetBundle {
  PackageAssetBundle(this.package);

  final String package;

  static const _packagesPrefix = 'packages/';

  @override
  Future<ByteData> load(String key) => rootBundle.load(
    key.startsWith(_packagesPrefix) ? key : '$_packagesPrefix$package/$key',
  );
}
