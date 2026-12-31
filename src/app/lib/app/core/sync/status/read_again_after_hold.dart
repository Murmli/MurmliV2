import 'dart:async';

/// Emits the result of [read] after every event of [changes] and once more when
/// the hold that [holdRemaining] reports has ended, which changes no table. A
/// hold extended meanwhile is waited out.
Stream<T> readAgainAfterHold<T>({
  required Stream<void> changes,
  required Duration? Function() holdRemaining,
  required Future<T> Function() read,
}) {
  final reads = StreamController<void>();
  Timer? holdEnd;

  void waitForHoldEnd() {
    holdEnd?.cancel();
    holdEnd = switch (holdRemaining()) {
      final remaining? => Timer(remaining, () {
        waitForHoldEnd();
        if (holdEnd == null) {
          reads.add(null);
        }
      }),
      null => null,
    };
  }

  reads.onListen = () {
    final subscription = changes.listen(
      (_) {
        waitForHoldEnd();
        reads.add(null);
      },
      onError: reads.addError,
      onDone: () {
        holdEnd?.cancel();
        unawaited(reads.close());
      },
    );
    reads
      ..onPause = subscription.pause
      ..onResume = subscription.resume
      ..onCancel = () {
        holdEnd?.cancel();
        return subscription.cancel();
      };
  };
  return reads.stream.asyncMap((_) => read());
}
