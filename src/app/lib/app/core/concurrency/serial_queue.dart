class SerialQueue {
  Future<void> _tail = Future.value();

  Future<T> add<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Completes once everything added so far has ended, failed or not.
  Future<void> get idle => _tail;
}
