import 'dart:async';

import '../environment/request_hold.dart';
import 'device_snapshot.dart';

/// What happens to a round once its request no longer waits.
enum HeldRoundEnd {
  /// Its own step completes it.
  resumed,

  /// The round of the following step completes it.
  followedUp,

  /// Like [followedUp], but the app has to drop the answer, because it
  /// discarded its token meanwhile.
  outdated,

  /// The app never learns the answer, because the account or the process ended.
  cutShort,
}

/// A round whose request waits while its device takes the following step.
class HeldRound {
  HeldRound(this.request);

  final RequestHold request;
  final _roundEnd = Completer<void>();
  final _release = Completer<HeldRoundEnd>();

  /// The local data right before the request went on.
  late final DeviceSnapshot before;

  /// Known from the release on, which a cancelled round does not wait for.
  Future<HeldRoundEnd> get end => _release.future;

  Future<T> track<T>(Future<T> round) => round.whenComplete(_roundEnd.complete);

  /// Also waits for a round that is cut short.
  Future<void> release(
    HeldRoundEnd end, {
    required DeviceSnapshot before,
  }) async {
    this.before = before;
    _release.complete(end);
    request.release();
    if (end == HeldRoundEnd.cutShort) {
      await _roundEnd.future;
    }
  }
}
