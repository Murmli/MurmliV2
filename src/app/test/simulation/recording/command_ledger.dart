import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_request.dart';

import 'sync_book.dart';

/// Every command one device ever queued. A command that leaves the queue
/// without a permitted reason throws a [StateError].
class CommandLedger {
  CommandLedger({required this._deviceName, required this._book});

  final String _deviceName;
  final SyncBook _book;

  final _open = <String, SyncCommand>{};
  final _ended = <String>{};
  final _sent = <String, SyncRequestCommand>{};
  final _answered = <String>{};
  final _parked = <String>{};
  final _withdrawn = <String>{};
  final _removedWithScope = <String>{};
  var _readExchangeCount = 0;

  List<SyncCommand> get openCommands => List.unmodifiable(_open.values);

  /// Expects the whole queue after every step of the device.
  void observe(List<SyncCommand> queued) =>
      _observe(queued, withdrawnIds: const {});

  /// Like [observe], after the user took back the commands [withdrawnIds],
  /// which may only leave the queue if no request carried them yet.
  void observeWithdrawal(
    List<SyncCommand> queued, {
    required Iterable<String> withdrawnIds,
  }) => _observe(queued, withdrawnIds: withdrawnIds.toSet());

  /// Ends every open command, after the local data was wiped.
  void observeSignOut() {
    _readNewExchanges();
    _throwIfSentUnobserved();
    _ended.addAll(_open.keys);
    _open.clear();
  }

  void _observe(List<SyncCommand> queued, {required Set<String> withdrawnIds}) {
    // Before the new commands are known, so that a scope removed earlier does
    // not excuse them.
    _readNewExchanges();
    for (final command in queued) {
      if (_ended.contains(command.id)) {
        _reportQueued(command, 'came back after its end');
      }
      if (_answered.contains(command.id)) {
        _reportQueued(command, 'is still queued after its final result');
      }
      if (_parked.contains(command.id)) {
        _reportQueued(command, 'is still queued although it had to be parked');
      }
      _open[command.id] = command;
    }
    _throwIfSentUnobserved();

    final queuedIds = {for (final command in queued) command.id};
    final missing = [
      for (final command in _open.values)
        if (!queuedIds.contains(command.id)) command,
    ];
    for (final command in missing) {
      final isWithdrawn = withdrawnIds.contains(command.id);
      final isPermitted =
          _answered.contains(command.id) ||
          _parked.contains(command.id) ||
          _removedWithScope.contains(command.id) ||
          (isWithdrawn && !_sent.containsKey(command.id));
      if (!isPermitted) {
        _reportQueued(
          command,
          isWithdrawn
              ? 'was withdrawn after it had been sent'
              : 'vanished without a permitted reason',
        );
      }
      _open.remove(command.id);
      _ended.add(command.id);
      if (isWithdrawn && !_answered.contains(command.id)) {
        _withdrawn.add(command.id);
      }
    }
  }

  void _readNewExchanges() {
    for (final exchange in _book.exchanges.skip(_readExchangeCount)) {
      if (exchange.deviceName != _deviceName) {
        continue;
      }
      for (final command in exchange.commands) {
        if (_withdrawn.contains(command.id)) {
          _reportSent(command, 'was sent although it had been withdrawn');
        }
        _sent[command.id] = command;
      }
      final response = exchange.response;
      if (response == null || !exchange.isReceived) {
        continue;
      }
      for (final result in response.results) {
        if (result.isFinal) {
          _answered.add(result.command.id);
        }
      }
      if (exchange.parkedCommand case final parked?) {
        _parked.add(parked.id);
      }
      final removedScopeIds = {
        for (final scope in response.removedScopes) scope.scopeId,
      };
      for (final command in _open.values) {
        if (removedScopeIds.contains(command.scopeId)) {
          _removedWithScope.add(command.id);
        }
      }
    }
    _readExchangeCount = _book.exchanges.length;
  }

  void _throwIfSentUnobserved() {
    for (final command in _sent.values) {
      if (!_open.containsKey(command.id) && !_ended.contains(command.id)) {
        _reportSent(command, 'was sent but never seen in the queue');
      }
    }
  }

  Never _reportSent(SyncRequestCommand command, String problem) => _report(
    problem,
    id: command.id,
    kind: command.kind,
    dataType: command.dataType,
    recordId: command.recordId,
  );

  Never _reportQueued(SyncCommand command, String problem) => _report(
    problem,
    id: command.id,
    kind: command.kind,
    dataType: command.dataType,
    recordId: command.recordId,
  );

  Never _report(
    String problem, {
    required String id,
    required String kind,
    required String dataType,
    required String recordId,
  }) => throw StateError(
    '$_deviceName: command $id ($kind $dataType $recordId) $problem',
  );
}
