import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../network/network_available_provider.dart';
import 'known_account_profile_provider.dart';

part 'display_name_step_due_provider.g.dart';

/// Whether the user has to confirm the display name before using the app. Not
/// while the profile is unknown or without a network, so nobody is locked out.
@Riverpod(keepAlive: true)
bool displayNameStepDue(Ref ref) {
  final isNetworkAvailable = ref.watch(networkAvailableProvider);
  final profile = ref.watch(knownAccountProfileProvider);
  return isNetworkAvailable && profile != null && !profile.displayNameConfirmed;
}
