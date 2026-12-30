import '../../device/simulated_device.dart';
import '../../environment/accounts/simulated_user.dart';
import '../../environment/simulation_bootstrap.dart';
import '../occurrence_counts.dart';
import '../random_step.dart';
import 'random_account_deletion.dart';

/// What the end of an account leads to. The devices that end it or learn of it
/// drop the commands they still have.
enum AccountDeletionEffect { deletion, accountGone, signedOut, droppedCommand }

/// Lets one of the [devices] delete the account of its user and every other
/// signed-in device of that user learn of it. Afterwards all devices of the
/// returned user are online and signed out, those of the others are as before.
/// Has to run while no request is open. The [origin] starts the lines of the
/// protocol.
Future<SimulatedUser> deleteAccount(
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
  final user = deletingDevice.user;
  final devicesOfUser = devicesOf(user, devices);
  for (final device in devicesOfUser) {
    device.isOffline = false;
  }
  protocol.add(
    '$origin, ${deletingDevice.name}: delete the account of ${user.name}',
  );
  if (deletingDevice.account == null) {
    await simulation.signIn(deletingDevice);
  }
  for (final device in devicesOfUser) {
    for (final _ in device.ledger.openCommands) {
      counts.add(AccountDeletionEffect.droppedCommand);
    }
  }
  await deletingDevice.deleteAccount();
  simulation.replaceDeletedAccount(user);
  counts.add(AccountDeletionEffect.deletion);

  for (final (index, device) in devices.indexed) {
    if (device.user != user || device == deletingDevice) {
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
  for (final device in devicesOfUser) {
    await device.expectNoAccount();
  }
  return user;
}
