import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/storage/preference_keys.dart';
import '../../../../core/storage/shared_preferences_provider.dart';

part 'longer_deletion_undo_provider.g.dart';

@Riverpod(keepAlive: true)
class LongerDeletionUndo extends _$LongerDeletionUndo {
  @override
  bool build() =>
      ref
          .watch(sharedPreferencesProvider)
          .getBool(PreferenceKeys.longerDeletionUndo) ??
      false;

  Future<void> select({required bool enabled}) async {
    await ref
        .read(sharedPreferencesProvider)
        .setBool(PreferenceKeys.longerDeletionUndo, enabled);
    state = enabled;
  }
}
