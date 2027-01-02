import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:app/app/features/settings/sync/account_settings_data_type.dart';

import '../../checks/expected_rows.dart';
import '../../recording/sync_book.dart';
import '../device_snapshot.dart';

/// Follows which settings a device keeps to itself after the server rejected
/// them because the account may not write.
class RejectedSettingsRule {
  RejectedSettingsRule({required this._deviceName, required this._book});

  final String _deviceName;
  final SyncBook _book;
  final _commands = <String, SyncCommand>{};
  final _endedIds = <String>{};
  SettingsOverrides _overrides = const {};
  var _readExchangeCount = 0;
  var _readCommandCount = 0;
  var _keptCount = 0;
  var _transferredCount = 0;

  /// Counts every value the device began to keep to itself.
  int get keptCount => _keptCount;

  /// Counts the kept values the app queued by itself once the account could
  /// write again.
  int get transferredCount => _transferredCount;

  /// Has to see every command before a request carries it.
  void noteQueue(List<SyncCommand> queued) {
    for (final command in queued) {
      if (command.dataType == const AccountSettingsDataType().name) {
        _commands[command.id] = command;
      }
    }
  }

  /// Has to run whenever the device has settled without an account.
  void forgetAccount() {
    _commands.clear();
    _readCommandCount = 0;
    _endedIds.clear();
    _overrides = const {};
    _readExchangeCount = _book.exchanges.length;
  }

  /// Has to run whenever the device has settled. [mayWrite] is null while the
  /// device does not know its account status.
  List<String> check({
    required SettingsOverrides overrides,
    required bool? mayWrite,
  }) {
    final exchanges = [
      for (final exchange in _book.exchanges.skip(_readExchangeCount))
        if (exchange.deviceName == _deviceName &&
            exchange.isReceived &&
            exchange.response != null)
          exchange,
    ];
    _readExchangeCount = _book.exchanges.length;
    final expected = {..._overrides};
    final rejectedFields = <String>{
      for (final exchange in exchanges) ..._apply(exchange, expected),
    };
    _count(overrides, mayWrite: mayWrite);
    final previousOverrides = _overrides;
    _overrides = overrides;
    if (mayWrite == null) {
      return const [];
    }
    if (mayWrite) {
      return [
        if (overrides.isNotEmpty)
          '$_deviceName: still keeps $overrides to itself although the account '
              'may write',
      ];
    }
    // The device may have sent its own values in between.
    if (exchanges.any(
      (exchange) => grantsRight(exchange.response!.scopes, 'mayWrite'),
    )) {
      return const [];
    }
    return [
      for (final field in rejectedFields)
        if (overrides[field] != expected[field])
          '$_deviceName: keeps $field ${overrides[field]} to itself after its '
              'rejection instead of ${expected[field]}',
      for (final MapEntry(key: field, :value) in previousOverrides.entries)
        if (!overrides.containsKey(field) && !rejectedFields.contains(field))
          '$_deviceName: no longer keeps $field $value to itself although the '
              'account may not write',
    ];
  }

  void _count(SettingsOverrides overrides, {required bool? mayWrite}) {
    final newCommands = [..._commands.values.skip(_readCommandCount)];
    _readCommandCount = _commands.length;
    _keptCount += overrides.entries
        .where((entry) => _overrides[entry.key] != entry.value)
        .length;
    // While the device keeps a value, no user can queue one.
    if (mayWrite ?? false) {
      _transferredCount += _overrides.entries
          .where(
            (entry) => newCommands.any(
              (command) => _fieldsOf(command)[entry.key] == entry.value,
            ),
          )
          .length;
    }
  }

  /// Adds to [overrides] what the device has to keep and returns the fields of
  /// every rejected command.
  Set<String> _apply(SyncExchange exchange, Map<String, Object> overrides) {
    final rejectedFields = <String>{};
    for (final result in exchange.response!.results) {
      final command = _commands[result.command.id];
      if (command == null || !result.isFinal || !_endedIds.add(command.id)) {
        continue;
      }
      if (result.status != SyncResultStatus.rejected) {
        continue;
      }
      final isKept = result.reason == SyncRejectionReason.accountMayNotWrite;
      for (final MapEntry(key: field, :value) in _fieldsOf(command).entries) {
        rejectedFields.add(field);
        if (isKept && !_isSetLater(field, command)) {
          overrides.putIfAbsent(field, () => value);
        }
      }
    }
    if (exchange.parkedCommand case final parked?) {
      _endedIds.add(parked.id);
    }
    return rejectedFields;
  }

  bool _isSetLater(String field, SyncCommand command) => _commands.values.any(
    (other) =>
        other.sequence > command.sequence &&
        !_endedIds.contains(other.id) &&
        _fieldsOf(other).containsKey(field),
  );
}

Map<String, Object> _fieldsOf(SyncCommand command) =>
    (jsonDecode(command.fields!) as Map<String, Object?>).cast();
