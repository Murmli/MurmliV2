import 'package:flutter_test/flutter_test.dart';

import '../../device/simulated_device.dart';

/// Lets one operation run at a time over all devices of a run, in the order of
/// the calls. Changing the display name touches every list of its user, so a
/// queue for each list would not keep them apart.
class OperationQueue {
  Future<void> _last = Future.value();

  /// Fails while a round of the [device] is held, because that round would wait
  /// for the operations of all others.
  Future<T> run<T>(SimulatedDevice device, Future<T> Function() operation) {
    if (device.isRoundHeld) {
      fail('${device.name}: an operation has to wait for the held round');
    }
    final result = _last.then((_) => operation());
    // The next one runs also after a failure, which the caller gets.
    _last = result.then((_) {}, onError: (Object _) {});
    return result;
  }
}
