import 'package:app/app/core/identifiers/new_uuid.dart';
import 'package:app/app/core/sync/sync_notice.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/membership_change.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device/device_sharing.dart';
import 'device/device_snapshot.dart';
import 'device/simulated_device.dart';
import 'environment/sharing/sharing_gate.dart';
import 'environment/simulation_bootstrap.dart';
import 'environment/simulation_environment.dart';
import 'recording/membership/membership_operation.dart';
import 'recording/sync_book.dart';

/// Two users share a list through every operation the app offers.
Future<void> convergeSharedLists(SimulationEnvironment environment) async {
  final simulation = await SimulationBootstrap.start(
    environment,
    apiUrls: environment.apiUrls,
  );
  final flow = await _SharingFlow.start(simulation);
  final invitationId = await flow.inviteAndLeave();
  await flow.joinAgainAndRemove(invitationId);
  await flow.handOverOwnership();
  await flow.endSharing();
  await flow.expectEqualDevices();
  simulation.guard.throwIfViolated();
}

class _SharingFlow {
  _SharingFlow._(this._simulation, this._first, this._second, this._listId);

  static Future<_SharingFlow> start(SimulationBootstrap simulation) async {
    final devices = [
      for (final (deviceName, userName) in [
        ('device c', 'user 2'),
        ('device d', 'user 3'),
      ])
        await simulation.createDevice(
          deviceName,
          user: simulation.createUser(userName),
        ),
    ];
    for (final device in devices) {
      await device.synchronize();
      await device.sharing.changeDisplayName(_newDisplayName());
    }
    final [first, second] = devices;
    final listId = await first.createList('Grillen');
    await first.synchronize();
    return _SharingFlow._(simulation, first, second, listId);
  }

  final SimulationBootstrap _simulation;

  final SimulatedDevice _first;
  final SimulatedDevice _second;
  final String _listId;

  SyncBook get _book => _simulation.book;

  Future<String> inviteAndLeave() async {
    final eggs = await _addWaitingItem(_first, 'Eier');
    final invitationId = await _invite(_first);
    _expectSyncedBefore(
      _first,
      commandId: eggs,
      kind: MembershipOperationKind.createInvitation,
    );

    await _join(invitationId);
    await _expectItems(_second, ['Eier']);

    final bread = await _addWaitingItem(_second, 'Brot');
    await _change(_second, const LeaveList());
    _expectSyncedBefore(
      _second,
      commandId: bread,
      kind: MembershipOperationKind.leave,
    );
    await _expectNoList(_second);
    await _second.expectNoNotices();

    await _first.synchronize();
    await _expectItems(_first, ['Brot', 'Eier']);
    await _expectMembers([_first], owner: _first, changedBy: _second);

    // The device remembers the invitation, which leaving does not end.
    final again = await _first.sharing.invite(_listId);
    expect(again, (
      invitationId: invitationId,
      rememberedId: invitationId,
      failure: null,
      fault: null,
    ));
    return invitationId;
  }

  Future<void> joinAgainAndRemove(String invitationId) async {
    await _join(invitationId);
    await _expectMembers([_first, _second], owner: _first, changedBy: _second);

    await _change(
      _first,
      RemoveMember(memberId: await _memberIdOf(_second), name: ''),
    );
    await _expectMembers([_first], owner: _first, changedBy: _first);

    await _second.synchronize();
    await _expectNoList(_second);
    await _expectRemovalNotice(_second);
  }

  Future<void> handOverOwnership() async {
    await _join(await _invite(_first));

    await _offer(_first, to: _second);
    await _expectOffer(isOpen: true, changedBy: _first);
    await _change(_first, const WithdrawOwnershipOffer());
    await _expectOffer(isOpen: false, changedBy: _first);

    await _offer(_first, to: _second);
    await _expectOffer(isOpen: true, changedBy: _first);
    await _acceptWithLostAnswer();
    await _expectMembers([_first, _second], owner: _second, changedBy: _second);

    await _offer(_second, to: _first);
    await _expectOffer(isOpen: true, changedBy: _second);
    await _change(_first, const DeclineOwnershipOffer());
    await _expectOffer(isOpen: false, changedBy: _first);
    await _expectMembers([_first, _second], owner: _second, changedBy: _first);
  }

  /// The server carries it out, but only the repetition tells the device.
  Future<void> _acceptWithLostAnswer() async {
    final previousCount = _book.membershipOperations.length;
    final outcome = await _second.sharing.changeMembership(
      _listId,
      const AcceptOwnershipOffer(),
      fault: SharingFault.answerLost,
      repeatsAfterFailure: true,
    );
    expect(outcome, (failure: null, fault: SharingFault.answerLost));

    final attempts = _book.membershipOperations.skip(previousCount).toList();
    expect(attempts.map((attempt) => attempt.kind), [
      MembershipOperationKind.acceptOwnershipOffer,
      MembershipOperationKind.acceptOwnershipOffer,
    ]);
    // A second execution would be rejected, because the offer is gone.
    expect(attempts.map((attempt) => attempt.rejection), [null, null]);
    expect(attempts.map((attempt) => attempt.isReceived), [false, true]);
    expect(attempts.first.operationId, isNotNull);
    expect(attempts.last.operationId, attempts.first.operationId);
  }

  Future<void> endSharing() async {
    final invitationId = await _invite(_second);
    expect(await _second.sharing.revoke(_listId, invitationId), (
      wasListed: true,
      rememberedId: invitationId,
      failure: null,
      fault: null,
    ));

    await _change(_second, const EndSharing());
    await _expectMembers([_second], owner: _second, changedBy: _second);
    await _expectItems(_second, ['Brot', 'Eier']);

    await _first.synchronize();
    await _expectNoList(_first);
    await _expectRemovalNotice(_first);
  }

  /// A fresh device of each user shows what the server has.
  Future<void> expectEqualDevices() async {
    for (final device in [_first, _second]) {
      await device.synchronize();
      device.expectNoReportedProblem();
      expect(device.ledger.openCommands, isEmpty, reason: device.name);
      final fresh = await _simulation.createDevice(
        'fresh ${device.name}',
        user: device.user,
      );
      await fresh.synchronize();
      final differences = describeDifferences(
        firstName: device.name,
        first: await readDeviceSnapshot(device.database),
        secondName: fresh.name,
        second: await readDeviceSnapshot(fresh.database),
      );
      expect(differences, isEmpty, reason: device.name);
    }
  }

  Future<String> _addWaitingItem(SimulatedDevice device, String text) async {
    await device.addItem(listId: _listId, text: text);
    return device.ledger.openCommands.single.id;
  }

  Future<String> _invite(SimulatedDevice device) async {
    final outcome = await device.sharing.invite(_listId);
    expect(outcome.failure, isNull, reason: device.name);
    expect(
      outcome.invitationId,
      isNot(outcome.rememberedId),
      reason: device.name,
    );
    return outcome.invitationId!;
  }

  Future<void> _join(String invitationId) async {
    expect(await _second.sharing.join(invitationId), (
      isListDelayed: false,
      failure: null,
      fault: null,
    ));
    await _first.synchronize();
  }

  Future<void> _offer(
    SimulatedDevice device, {
    required SimulatedDevice to,
  }) async => _change(
    device,
    OfferOwnership(memberId: await _memberIdOf(to), name: ''),
  );

  Future<void> _change(SimulatedDevice device, MembershipChange change) async {
    const MembershipOutcome success = (failure: null, fault: null);
    expect(
      await device.sharing.changeMembership(_listId, change),
      success,
      reason: '${device.name}: ${change.runtimeType}',
    );
  }

  /// The id is the same on every device of the list.
  Future<String> _memberIdOf(SimulatedDevice device) async =>
      (await device.sharing.readMembers(_listId))
          .singleWhere((member) => member.isOwn)
          .id;

  /// The device that made the change must know its result without another round.
  Future<void> _expectMembers(
    List<SimulatedDevice> members, {
    required SimulatedDevice owner,
    required SimulatedDevice changedBy,
  }) async {
    for (final device in members) {
      if (device != changedBy) {
        await device.synchronize();
      }
      expect(
        {
          for (final member in await device.sharing.readMembers(_listId))
            member.id: member.isOwner,
        },
        {
          for (final member in members)
            await _memberIdOf(member): member == owner,
        },
        reason: device.name,
      );
    }
  }

  /// Like [_expectMembers].
  Future<void> _expectOffer({
    required bool isOpen,
    required SimulatedDevice changedBy,
  }) async {
    for (final device in [_first, _second]) {
      if (device != changedBy) {
        await device.synchronize();
      }
      final members = await device.sharing.readMembers(_listId);
      expect(
        members.any((member) => member.isOwnershipOffered),
        isOpen,
        reason: device.name,
      );
    }
  }

  Future<void> _expectItems(SimulatedDevice device, List<String> names) async {
    final database = device.database;
    final items = await (database.select(
      database.shoppingListItems,
    )..where((item) => item.scopeId.equals(_listId))).get();
    expect(
      items.map((item) => item.name),
      unorderedEquals(names),
      reason: device.name,
    );
  }

  Future<void> _expectNoList(SimulatedDevice device) async {
    final snapshot = await readDeviceSnapshot(device.database);
    expect(
      snapshot['shopping_lists'],
      isNot(contains(_listId)),
      reason: device.name,
    );
    await _expectItems(device, []);
  }

  Future<void> _expectRemovalNotice(SimulatedDevice device) async {
    final notices = await device.database
        .select(device.database.syncNotices)
        .get();
    expect(notices.map((notice) => (notice.kind, notice.scopeId)), [
      (SyncNoticeKind.removedScope.name, _listId),
    ], reason: device.name);
  }

  void _expectSyncedBefore(
    SimulatedDevice device, {
    required String commandId,
    required MembershipOperationKind kind,
  }) {
    final operation = _book.membershipOperations.lastWhere(
      (operation) =>
          operation.deviceName == device.name && operation.kind == kind,
    );
    final index = _book.exchanges.indexWhere(
      (exchange) =>
          exchange.deviceName == device.name &&
          exchange.commands.any((command) => command.id == commandId),
    );
    expect(index, isNot(-1), reason: '${device.name}: ${kind.name}');
    expect(
      index,
      lessThan(operation.precedingExchangeCount),
      reason: '${device.name}: ${kind.name}',
    );
  }
}

/// Unique, so that no user of another run has the same name.
String _newDisplayName() => 'Person ${newUuid().substring(24)}';
