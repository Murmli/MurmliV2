import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/features/shopping_list/providers/screen/shopping_debug_tools_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/preferences.dart';
import '../../../../../helpers/provider_container.dart';

void main() {
  Future<bool> debugToolsOf({
    required bool debugBuild,
    required Flavor flavor,
  }) async {
    final container = createContainer(
      await createPreferences(),
      debugBuild: debugBuild,
      flavor: flavor,
    );
    return container.read(shoppingDebugToolsProvider);
  }

  test('are on in a debug build of the development flavor', () async {
    expect(
      await debugToolsOf(debugBuild: true, flavor: Flavor.development),
      isTrue,
    );
  });

  test('are on in a release build of the local flavor', () async {
    expect(await debugToolsOf(debugBuild: false, flavor: Flavor.local), isTrue);
  });

  test('are off in a release build of the development flavor', () async {
    expect(
      await debugToolsOf(debugBuild: false, flavor: Flavor.development),
      isFalse,
    );
  });

  test('are off in a release build of the production flavor', () async {
    expect(
      await debugToolsOf(debugBuild: false, flavor: Flavor.production),
      isFalse,
    );
  });
}
