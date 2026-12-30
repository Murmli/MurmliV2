import 'dart:async';

/// Where a held sync request waits: before the server sees it, or after the
/// server answered and before the app learns how the request ended.
enum HoldPoint { beforeSending, beforeDelivery }

/// Keeps one sync request waiting at [point] until [release].
class RequestHold {
  RequestHold(this.point);

  final HoldPoint point;
  final _reached = Completer<void>();
  final _released = Completer<void>();
  var _wasOvertaken = false;
  late final bool _carriesToken;

  /// Whether the app has to drop the answer, although it arrives.
  var isAnswerOutdated = false;

  Future<void> get reached => _reached.future;

  bool get isReached => _reached.isCompleted;

  /// Whether the device sent another sync request before the release.
  bool get wasOvertaken => _wasOvertaken;

  /// Known once the request is there.
  bool get carriesToken => _carriesToken;

  void release() => _released.complete();

  Future<void> waitAt(HoldPoint current) async {
    if (current != point) {
      return;
    }
    if (!isReached) {
      _reached.complete();
    }
    await _released.future;
  }
}

class UnfinishedRequests {
  final _ends = <Future<void>>{};

  Future<T> track<T>(Future<T> request) {
    final end = request.then<void>((_) {}, onError: (Object _) {});
    _ends.add(end);
    unawaited(end.whenComplete(() => _ends.remove(end)));
    return request;
  }

  /// Also waits for requests whose end the app no longer learns.
  Future<void> untilIdle() => Future.wait(_ends.toList());
}

/// Every sync request of one device passes here, whichever process sent it.
class RequestGate {
  final _unfinished = UnfinishedRequests();
  RequestHold? _next;
  RequestHold? _last;
  var _requestCount = 0;

  int get requestCount => _requestCount;

  RequestHold holdNext(HoldPoint point) => _next = RequestHold(point);

  Future<T> pass<T>(
    Future<T> Function(RequestHold? hold) serve, {
    required bool carriesToken,
  }) {
    _requestCount++;
    if (_last case final last? when !last._released.isCompleted) {
      last._wasOvertaken = true;
    }
    final hold = _next?.._carriesToken = carriesToken;
    _next = null;
    _last = hold ?? _last;
    return _unfinished.track(serve(hold));
  }

  Future<void> untilIdle() => _unfinished.untilIdle();
}
