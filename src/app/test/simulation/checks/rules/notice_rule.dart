import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:app/app/core/sync/sync_notice.dart';

import '../../recording/sync_book.dart';
import '../device_observation.dart';

/// A device has exactly the notices the answers it received demand, and the
/// answers remove exactly what its user no longer sees.
class NoticeRule {
  final _expectedNotices = <String, List<String>>{};

  /// The commands whose final result reached their device.
  final _receivedResultIds = <String>{};

  /// Has to see the received answers of each device in their order.
  void demand(SyncExchange exchange, RecordedResponse response) {
    final notices = _expectedNotices.putIfAbsent(exchange.deviceName, () => []);
    final removedScopeIds = <String>{};
    for (final scope in response.removedScopes) {
      removedScopeIds.add(scope.scopeId);
      if (!scope.removedByOwnAccount) {
        notices.add(_describeRemoval(scope.scopeId));
      }
    }
    for (final result in response.results) {
      final RecordedResult(:command, :status, :reason) = result;
      if (!result.isFinal || !_receivedResultIds.add(command.id)) {
        continue;
      }
      if (status == SyncResultStatus.rejected &&
          !removedScopeIds.contains(command.scopeId)) {
        notices.add(
          _describeLostCommand(
            scopeId: command.scopeId,
            dataType: command.dataType,
            recordId: command.recordId,
            commandKind: command.kind,
            reason: reason?.name,
          ),
        );
      }
    }
    if (exchange.parkedCommand case final parked?) {
      notices.add(
        _describeLostCommand(
          noticeKind: SyncNoticeKind.parkedCommand.name,
          scopeId: parked.scopeId,
          dataType: parked.dataType,
          recordId: parked.recordId,
          commandKind: parked.kind,
          reason: null,
        ),
      );
    }
  }

  /// Has to see every answer to a device, also a lost one. The device knows the
  /// [knownScopeIds] from its last received answer, whose token it sent, and
  /// has to have the [visibleScopeIds] after this one.
  List<String> checkRemovals(
    SyncExchange exchange,
    RecordedResponse response, {
    required Set<String> knownScopeIds,
    required Set<String> visibleScopeIds,
  }) {
    final removedScopeIds = {
      for (final scope in response.removedScopes) scope.scopeId,
    };
    final targetedScopeIds = {
      for (final command in exchange.commands) command.scopeId,
    };
    return [
      // Without a token the server cannot know what the device has.
      if (exchange.hasToken || !response.coversAllScopes)
        for (final scopeId in knownScopeIds)
          if (!visibleScopeIds.contains(scopeId) &&
              !removedScopeIds.contains(scopeId))
            'notices: ${exchange.deviceName}: the answer does not remove the '
                'scope $scopeId, which its user has lost',
      for (final scopeId in removedScopeIds)
        if (visibleScopeIds.contains(scopeId))
          'notices: ${exchange.deviceName}: the answer removes the scope '
              '$scopeId, which its user still sees'
        else if (!knownScopeIds.contains(scopeId) &&
            !targetedScopeIds.contains(scopeId))
          'notices: ${exchange.deviceName}: the answer removes the scope '
              '$scopeId, which the device does not know',
    ];
  }

  /// A sign-out removes every notice.
  void forget(String deviceName) => _expectedNotices.remove(deviceName);

  List<String> check(DeviceObservation device) {
    final missing = [...?_expectedNotices[device.name]];
    final superfluous = [
      for (final notice in device.notices.map(_describeNotice))
        if (!missing.remove(notice)) notice,
    ];
    return [
      for (final notice in missing) 'notices: ${device.name}: missing $notice',
      for (final notice in superfluous)
        'notices: ${device.name}: superfluous $notice',
    ];
  }
}

String _describeNotice(SyncNoticeRow notice) =>
    notice.kind == SyncNoticeKind.removedScope.name
    ? _describeRemoval(notice.scopeId)
    : _describeLostCommand(
        noticeKind: notice.kind,
        scopeId: notice.scopeId,
        dataType: notice.dataType,
        recordId: notice.recordId,
        commandKind: notice.commandKind,
        reason: notice.reason,
      );

String _describeRemoval(String scopeId) => 'removedScope of the scope $scopeId';

String _describeLostCommand({
  String noticeKind = 'rejectedCommand',
  required String scopeId,
  required String? dataType,
  required String? recordId,
  required String? commandKind,
  required String? reason,
}) =>
    '$noticeKind of $commandKind $dataType $recordId in the scope $scopeId, '
    'reason $reason';
