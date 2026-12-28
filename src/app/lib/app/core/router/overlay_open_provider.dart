import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'app_router_provider.dart';

part 'overlay_open_provider.g.dart';

/// Whether a sheet, dialog or menu covers the page.
@Riverpod(keepAlive: true)
class OverlayOpen extends _$OverlayOpen {
  @override
  bool build() {
    final observer = ref.watch(appRouterProvider).pagelessRoutesObserver;
    // The navigator may notify while it builds, when no state may change.
    void update() => scheduleMicrotask(() {
      if (ref.mounted) {
        state = observer.hasPagelessTopRoute;
      }
    });
    observer.addListener(update);
    ref.onDispose(() => observer.removeListener(update));
    return observer.hasPagelessTopRoute;
  }
}
