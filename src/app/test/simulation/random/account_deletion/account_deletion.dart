import '../../device/simulated_device.dart';
import '../../environment/simulation_bootstrap.dart';
import '../occurrence_counts.dart';
import '../random_step.dart';
import 'random_account_deletion.dart';

/// What the end of an account leads to. The devices that end it or learn of it
/// drop the commands they still have.
enum AccountDeletionEffect { deletion, accountGone, signedOut, droppedCommand }

/// Lets one device delete the account and every other signed-in one learn of
/// it. Afterwards all devices are online and signed out. Has to run while no
/// request is open. The [origin] starts the lines of the protocol.
Future<void> deleteAccount(
  RandomAccountDeletion drawn, {
  required SimulationBootstrap simulation,
  required List<SimulatedDevice> devices,
  required String origin,
  required List<String> protocol,
  required OccurrenceCounts<AccountDeletionEffect> counts,
}) async {
  final readyDevices = [
    for (final device in devices)
      if (device.account != null && !device.isOffline) device,
  ];
  final deletingDevice = pickTarget(
    drawn.device,
    readyDevices.isEmpty ? devices : readyDevices,
  );
  for (final device in devices) {
    device.isOffline = false;
  }
  protocol.add('$origin, ${deletingDevice.name}: delete the account');
  if (deletingDevice.account == null) {
    await simulation.signIn(deletingDevice);
  }
  for (final device in devices) {
    for (final _ in device.ledger.openCommands) {
      counts.add(AccountDeletionEffect.droppedCommand);
    }
  }
  await deletingDevice.deleteAccount();
  simulation.replaceDeletedAccount(deletingDevice.user);
  counts.add(AccountDeletionEffect.deletion);

  for (final (index, device) in devices.indexed) {
    if (device == deletingDevice) {
      continue;
    }
    final line = '$origin, ${device.name}: ';
    if (device.account == null) {
      protocol.add('${line}was signed out before');
    } else if ((drawn.restarts >> index).isOdd) {
      protocol.add('${line}restart after the deletion');
      await device.restartAfterAccountDeletion();
      counts.add(AccountDeletionEffect.signedOut);
    } else {
      protocol.add('${line}synchronize after the deletion');
      final learnedFromServer = await device.synchronizeAfterAccountDeletion();
      counts.add(
        learnedFromServer
            ? AccountDeletionEffect.accountGone
            : AccountDeletionEffect.signedOut,
      );
    }
  }
  for (final device in devices) {
    await device.expectNoAccount();
  }
}
