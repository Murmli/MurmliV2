import '../../recording/sync_book.dart';

/// Counts the records a device may have on the server. A restore brings back
/// what was deleted since the snapshot, and the device only learns of that from
/// its next answer. Until then everything it saw since the snapshot counts.
class SeenRecords {
  SeenRecords(this._book);

  final SyncBook _book;
  final _seenIds = <String, Set<String>>{};
  var _hasSnapshot = false;
  int? _exchangeCountAtRestore;

  void noteServerSnapshot() => _hasSnapshot = true;

  void noteServerRestore() => _exchangeCountAtRestore = _book.exchanges.length;

  /// Has to run once the account of the device was deleted, whose records do not
  /// count for the next one.
  void forget(String deviceName) => _seenIds.remove(deviceName);

  /// Has to see the [currentIds] of the device before each of its actions.
  int countWith(String deviceName, Iterable<String> currentIds) =>
      !_hasSnapshot || _hasAnswerSinceRestore(deviceName)
      ? currentIds.length
      : (_seenIds.putIfAbsent(deviceName, () => {})..addAll(currentIds)).length;

  bool _hasAnswerSinceRestore(String deviceName) =>
      switch (_exchangeCountAtRestore) {
        null => false,
        final count =>
          _book.exchanges
              .skip(count)
              .any(
                (exchange) =>
                    exchange.deviceName == deviceName &&
                    exchange.response != null &&
                    exchange.isReceived,
              ),
      };
}
