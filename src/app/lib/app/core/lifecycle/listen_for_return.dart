import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../network/network_available_provider.dart';
import 'app_foreground_provider.dart';

/// Calls [onReturn] when the app returns to the foreground and when the
/// network returns, until the provider of [ref] rebuilds.
void listenForReturn(Ref ref, void Function() onReturn) => ref
  ..listen(appForegroundProvider, (_, isForeground) {
    if (isForeground) {
      onReturn();
    }
  })
  ..listen(networkAvailableProvider, (previous, isAvailable) {
    if (previous == false && isAvailable) {
      onReturn();
    }
  });
