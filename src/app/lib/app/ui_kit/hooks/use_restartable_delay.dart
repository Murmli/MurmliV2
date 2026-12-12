import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';

/// Calls [onElapsed] once [duration] has passed since the last call of the
/// returned `restart`. Nothing runs before the first `restart` or after the
/// widget is disposed.
void Function() useRestartableDelay(
  Duration duration,
  void Function() onElapsed,
) {
  final timer = useRef<Timer?>(null);
  final latestOnElapsed = useRef(onElapsed)..value = onElapsed;
  useEffect(
    () =>
        () => timer.value?.cancel(),
    const [],
  );
  return useCallback(() {
    timer.value?.cancel();
    timer.value = Timer(duration, () => latestOnElapsed.value());
  }, [duration]);
}
