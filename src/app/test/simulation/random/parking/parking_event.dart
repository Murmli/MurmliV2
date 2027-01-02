import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/features/settings/sync/account_settings_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../device/simulated_device.dart';
import '../../environment/accounts/simulated_user.dart';
import '../../environment/network_fault.dart';
import '../../environment/simulation_bootstrap.dart';
import '../../recording/parking/parking_rule.dart';
import '../device_actions.dart';
import '../occurrence_counts.dart';
import '../random_step.dart';
import 'random_parking.dart';

/// How a command came to be parked and what followed.
enum ParkingEffect {
  parking,
  create,
  rename,

  /// The fifth failure came after the jump.
  fifthFailure,

  /// Only the hour was missing before the jump.
  hourPassed,
  processedBefore,
  restart,
  noRestart,
}

/// Lets a command of one device fail before and after a jump of the clocks
/// until the app has to park it. Has to run while no request is open and no
/// other device acts.
class ParkingEvent {
  ParkingEvent(
    RandomParking drawn, {
    required this._simulation,
    required List<SimulatedDevice> devices,
    required this._actions,
    required this._origin,
    required this._protocol,
    required this._counts,
    required this._checkDevice,
  }) : _plan = planParking(drawn),
       _device = _pickDevice(drawn, devices);

  final ParkingPlan _plan;
  final SimulatedDevice _device;
  final SimulationBootstrap _simulation;
  final DeviceActions _actions;

  /// Starts the lines of the protocol.
  final String _origin;
  final List<String> _protocol;
  final OccurrenceCounts<ParkingEffect> _counts;
  final Future<void> Function(SimulatedDevice device) _checkDevice;

  late final String _listId;
  late final SyncCommand _command;

  /// The account of this user has to be allowed to write from before [prepare]
  /// until the end of [finish].
  SimulatedUser get user => _device.user;

  static SimulatedDevice _pickDevice(
    RandomParking drawn,
    List<SimulatedDevice> devices,
  ) {
    final readyDevices = [
      for (final device in devices)
        if (device.account != null && !device.isOffline) device,
    ];
    return pickTarget(
      drawn.device,
      readyDevices.isEmpty ? devices : readyDevices,
    );
  }

  /// Has to run before the jump.
  Future<void> prepare() async {
    await _emptyQueue();
    await _writeCommand();
    if (_plan.isProcessedBefore) {
      _note('the server applies the command, the answer gets lost');
      await _synchronizeWith(NetworkFault.answerLost);
    }
    _device.armedFault.liftLimitOf(_command.id);
    await _failCommand(times: _plan.failuresBeforeJump);
    await _restartIfPlanned('before the jump');
    await _checkDevice(_device);
  }

  /// Has to run after the server cleaned up behind the jump.
  Future<void> finish() async {
    if (_plan.failuresBeforeJump < failuresBeforeParking) {
      await _failCommand(
        times: failuresBeforeParking - 1 - _plan.failuresBeforeJump,
      );
    }
    final listLabel = _actions.listLabel(_listId);
    _note('add an item to $listLabel');
    await _actions.addItem(_device, _listId);
    await _checkDevice(_device);

    await _failCommand(times: 1);
    if (!_simulation.book
        .parkedCommandsOf(_device.name)
        .any((command) => command.id == _command.id)) {
      fail('${_device.name}: command ${_command.id} is not due to be parked');
    }
    // Until the next answer the device still shows the effect of the parked
    // command, so no check fits here.
    await _restartIfPlanned('after parking the command');
    await _fetchFullState();
    await _checkDevice(_device);
    _countEffects();
  }

  Future<void> _emptyQueue() async {
    if (_device.isOffline) {
      _note('come back online');
      _device.isOffline = false;
    }
    if (_device.account == null) {
      _note('sign in');
      await _simulation.signIn(_device);
    }
    _note('empty the queue');
    await _device.sendToBackground();
    if (_hasOnlySettingsQueued) {
      // The first round may have told the device that it may write again.
      await _checkDevice(_device);
      _note('send the settings the device kept to itself');
      await _device.synchronize();
    }
    if (_device.ledger.openCommands.isNotEmpty) {
      fail('${_device.name}: the queue is not empty after a full sync');
    }
    await _checkDevice(_device);
  }

  bool get _hasOnlySettingsQueued {
    final queued = _device.ledger.openCommands;
    return queued.isNotEmpty &&
        queued.every(
          (command) => command.dataType == const AccountSettingsDataType().name,
        );
  }

  Future<void> _writeCommand() async {
    _note('create a list');
    _listId = await _actions.createList(_device);
    if (_plan.target == ParkingTarget.rename) {
      _note('synchronize and rename ${_actions.listLabel(_listId)}');
      await _device.synchronize();
      await _actions.renameList(_device, _listId);
    }
    _command = _device.ledger.openCommands.single;
    await _checkDevice(_device);
  }

  Future<void> _failCommand({required int times}) async {
    _note('the command fails, times $times');
    for (var failure = 0; failure < times; failure++) {
      await _synchronizeWith(NetworkFault.commandFailed);
    }
  }

  Future<void> _restartIfPlanned(String moment) async {
    if (_plan.restarts) {
      _note('restart $moment');
      await _device.restart();
    }
  }

  Future<void> _synchronizeWith(NetworkFault fault) async {
    final effective = await _device.synchronize(
      fault: (fault: fault, target: 0),
    );
    if (effective != fault) {
      fail(
        '${_device.name}: the round met ${effective?.name} instead of '
        '${fault.name}',
      );
    }
  }

  Future<void> _fetchFullState() async {
    final exchanges = _simulation.book.exchanges;
    final previousCount = exchanges.length;
    _note('synchronize after parking the command');
    await _device.synchronize();
    final next = exchanges
        .skip(previousCount)
        .firstWhere((exchange) => exchange.deviceName == _device.name);
    if (next.hasToken || next.response?.coversAllScopes != true) {
      fail(
        '${_device.name}: the first round after parking a command did not '
        'fetch the full state',
      );
    }
  }

  void _countEffects() => [
    ParkingEffect.parking,
    switch (_plan.target) {
      ParkingTarget.create => ParkingEffect.create,
      ParkingTarget.rename => ParkingEffect.rename,
    },
    if (_plan.failuresBeforeJump < failuresBeforeParking)
      ParkingEffect.fifthFailure
    else
      ParkingEffect.hourPassed,
    if (_plan.isProcessedBefore) ParkingEffect.processedBefore,
    if (_plan.restarts) ParkingEffect.restart else ParkingEffect.noRestart,
  ].forEach(_counts.add);

  void _note(String description) =>
      _protocol.add('$_origin, ${_device.name}: $description');
}
