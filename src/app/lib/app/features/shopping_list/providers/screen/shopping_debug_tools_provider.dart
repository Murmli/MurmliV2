import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/build_mode/debug_build_provider.dart';
import '../../../../core/flavor/flavor.dart';
import '../../../../core/flavor/flavor_provider.dart';

part 'shopping_debug_tools_provider.g.dart';

@Riverpod(keepAlive: true)
bool shoppingDebugTools(Ref ref) =>
    ref.watch(debugBuildProvider) ||
    const {
      Flavor.local,
      Flavor.development,
    }.contains(ref.watch(flavorProvider));
