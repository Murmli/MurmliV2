/// Whether a device sent a request while another one of its own was open.
enum RequestOverlap { overlapping, separate }

/// The sync requests that are on their way to the server or wait for its
/// answer. A request counts until its answer is recorded, even if the app
/// cancelled it.
class OpenExchanges {
  final _open = <({String deviceName, Future<void> end})>[];
  var _hasOverlapped = false;
  var _requestOverlaps = <RequestOverlap>[];

  Future<T> track<T>(String deviceName, Future<T> Function() exchange) {
    _requestOverlaps.add(
      countOf(deviceName) > 0
          ? RequestOverlap.overlapping
          : RequestOverlap.separate,
    );
    final result = exchange();
    final entry = (
      deviceName: deviceName,
      end: result.then<void>((_) {}, onError: (Object _) {}),
    );
    _open.add(entry);
    _hasOverlapped |= _open.any((other) => other.deviceName != deviceName);
    return result.whenComplete(() => _open.remove(entry));
  }

  int countOf(String deviceName) => _openOf(deviceName).length;

  Future<void> untilNoneOf(String deviceName) async {
    while (countOf(deviceName) > 0) {
      await _openOf(deviceName).first.end;
    }
  }

  /// Whether two devices had an open request at the same time since the last
  /// call.
  bool takeOverlap() {
    final hasOverlapped = _hasOverlapped;
    _hasOverlapped = false;
    return hasOverlapped;
  }

  /// One entry for every request since the last call.
  List<RequestOverlap> takeRequestOverlaps() {
    final overlaps = _requestOverlaps;
    _requestOverlaps = [];
    return overlaps;
  }

  Iterable<({String deviceName, Future<void> end})> _openOf(
    String deviceName,
  ) => _open.where((exchange) => exchange.deviceName == deviceName);
}
