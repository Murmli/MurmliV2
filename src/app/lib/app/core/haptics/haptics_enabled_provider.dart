import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../ui_kit/foundations/app_haptics.dart';
import '../storage/preference_keys.dart';
import '../storage/shared_preferences_provider.dart';

part 'haptics_enabled_provider.g.dart';

@Riverpod(keepAlive: true)
class HapticsEnabled extends _$HapticsEnabled {
  @override
  bool build() {
    final enabled =
        ref
            .watch(sharedPreferencesProvider)
            .getBool(PreferenceKeys.hapticsEnabled) ??
        true;
    AppHaptics.enabled = enabled;
    return enabled;
  }

  Future<void> select({required bool enabled}) async {
    await ref
        .read(sharedPreferencesProvider)
        .setBool(PreferenceKeys.hapticsEnabled, enabled);
    AppHaptics.enabled = enabled;
    state = enabled;
  }
}
