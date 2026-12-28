import 'package:app/app/core/time/retry_backoff.dart';
import 'package:flutter_test/flutter_test.dart';

import '../sync/sync_test_setup.dart';

void main() {
  test('nextDelay draws from growing steps, stays at the last one and starts '
      'over after reset', () {
    final backoff = RetryBackoff(FixedRandom(0.5));

    final delays = [for (var draw = 0; draw < 7; draw++) backoff.nextDelay()];
    backoff.reset();
    final delayAfterReset = backoff.nextDelay();

    expect(delays, const [
      Duration(milliseconds: 500),
      Duration(seconds: 1),
      Duration(milliseconds: 2500),
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 30),
      Duration(seconds: 30),
    ]);
    expect(delayAfterReset, const Duration(milliseconds: 500));
  });
}
