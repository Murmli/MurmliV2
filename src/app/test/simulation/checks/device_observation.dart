import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_request.dart';

import '../device/device_snapshot.dart';
import '../device/simulated_device.dart';
import 'expected_rows.dart';
import 'queued_changes.dart';

/// What a device holds after a step.
typedef DeviceObservation = ({
  String name,
  String userName,
  bool isSignedIn,
  DeviceSnapshot snapshot,
  List<SyncCommand> queue,
  List<SyncNoticeRow> notices,
  List<String> problems,
  int truncatedAnswerCount,
  List<SyncRequestCommand> parkedCommands,
});

Future<DeviceObservation> observeDevice(SimulatedDevice device) async {
  final database = device.database;
  return (
    name: device.name,
    userName: device.user.name,
    isSignedIn: device.account != null,
    snapshot: await readDeviceSnapshot(database),
    queue: await database.select(database.syncCommands).get(),
    notices: await database.select(database.syncNotices).get(),
    problems: device.reportedProblems,
    truncatedAnswerCount: device.armedFault.truncatedAnswerCount,
    parkedCommands: device.book.parkedCommandsOf(device.name),
  );
}

/// Without a [basis] the device never got an answer since it signed in.
List<String> checkShownState(
  DeviceObservation device, {
  required DeviceSnapshot? basis,
}) => [
  for (final difference in describeDifferences(
    firstName: device.name,
    first: device.snapshot,
    secondName: 'the expected state',
    second: withQueuedChanges(basis ?? emptySnapshot(), device.queue),
  ))
    'shown state: $difference',
];

List<String> checkEmptyQueue(DeviceObservation device) => [
  for (final command in device.queue)
    'empty queue: ${device.name} still has command ${command.id} '
        '(${command.kind} ${command.dataType} ${command.recordId})',
];
