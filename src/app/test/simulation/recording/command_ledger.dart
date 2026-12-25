import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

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
  final _removedWithScope = <String>{};
  var _readExchangeCount = 0;

  List<SyncCommand> get openCommands => List.unmodifiable(_open.values);

  /// Expects the whole queue after every step of the device.
  void observe(List<SyncCommand> queued) =>
      _observe(queued, allowsWithdrawal: false);

  /// Like [observe], after the user took back commands no request carried yet.
  void observeWithdrawal(List<SyncCommand> queued) =>
      _observe(queued, allowsWithdrawal: true);

  /// Ends every open command, after the local data was wiped.
  void observeSignOut() {
    _readNewExchanges();
    _throwIfSentUnobserved();
    _ended.addAll(_open.keys);
    _open.clear();
  }

  void _observe(List<SyncCommand> queued, {required bool allowsWithdrawal}) {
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
      _open[command.id] = command;
    }
    _throwIfSentUnobserved();

    final queuedIds = {for (final command in queued) command.id};
    final missing = [
      for (final command in _open.values)
        if (!queuedIds.contains(command.id)) command,
    ];
    for (final command in missing) {
      final isPermitted =
          _answered.contains(command.id) ||
          _removedWithScope.contains(command.id) ||
          (allowsWithdrawal && !_sent.containsKey(command.id));
      if (!isPermitted) {
        _reportQueued(
          command,
          allowsWithdrawal
              ? 'was withdrawn after it had been sent'
              : 'vanished without a permitted reason',
        );
      }
      _open.remove(command.id);
      _ended.add(command.id);
    }
  }

  void _readNewExchanges() {
    for (final exchange in _book.exchanges.skip(_readExchangeCount)) {
      if (exchange.deviceName != _deviceName) {
        continue;
      }
      for (final command in exchange.commands) {
        _sent[command.id] = command;
      }
      final response = exchange.response;
      if (response == null) {
        continue;
      }
      for (final result in response.results) {
        if (_isFinal(result.status)) {
          _answered.add(result.command.id);
        }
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
        _report(
          'was sent but never seen in the queue',
          id: command.id,
          kind: command.kind,
          dataType: command.dataType,
          recordId: command.recordId,
        );
      }
    }
  }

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

bool _isFinal(SyncResultStatus status) => switch (status) {
  SyncResultStatus.applied ||
  SyncResultStatus.ignored ||
  SyncResultStatus.rejected => true,
  SyncResultStatus.failed ||
  SyncResultStatus.accepted ||
  SyncResultStatus.alreadyProcessed => false,
};
