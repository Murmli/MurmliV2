import '../request_hold.dart';

/// What goes wrong with one request that changes the membership of a list.
enum SharingFault {
  requestLost,
  serverUnavailable,

  /// From here on the server processes the request.
  answerLost,
  errorAfterProcessing,
}

/// Every sharing request of one device passes here, whichever process sent it.
class SharingGate {
  final _unfinished = UnfinishedRequests();
  SharingFault? _armed;
  SharingFault? _effective;

  /// The [fault] waits for the next request that changes something.
  void arm(SharingFault fault) => _armed = fault;

  SharingFault? takeFault() {
    final armed = _armed;
    if (armed != null) {
      _armed = null;
      _effective = armed;
    }
    return armed;
  }

  /// Ends the operation the fault was armed for, so that a later one never
  /// meets it, and returns the fault if it took effect.
  SharingFault? disarm() {
    final effective = _effective;
    _armed = null;
    _effective = null;
    return effective;
  }

  Future<T> pass<T>(Future<T> request) => _unfinished.track(request);

  Future<void> untilIdle() => _unfinished.untilIdle();
}
