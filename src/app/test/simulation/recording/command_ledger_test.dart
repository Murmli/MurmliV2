import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../checks/recorded_exchanges.dart';
import 'command_ledger.dart';
import 'parking/parking_rule.dart';
import 'sync_book.dart';

SyncCommand _command(String id, {String scopeId = 'scope'}) => SyncCommand(
  sequence: 1,
  id: id,
  kind: 'set',
  scopeId: scopeId,
  dataType: 'shoppingItem',
  recordId: 'record of $id',
  time: 1,
  failedAttempts: 0,
);

void main() {
  late SyncBook book;
  late CommandLedger ledger;

  setUp(() {
    book = SyncBook();
    ledger = CommandLedger(deviceName: 'device a', book: book);
  });

  void exchange({
    String deviceName = 'device a',
    List<SyncCommand> sent = const [],
    int statusCode = 200,
    String? status,
    List<String> removedScopeIds = const [],
    bool isReceived = true,
    DeliveredFailure? failure,
  }) => book.record(
    deviceName: deviceName,
    userName: defaultUserName,
    request: {
      'dataTypes': ['shoppingItem'],
      'commands': [
        for (final command in sent)
          {
            'id': command.id,
            'kind': command.kind,
            'scopeId': command.scopeId,
            'dataType': command.dataType,
            'recordId': command.recordId,
            'time': command.time,
          },
      ],
    },
    statusCode: statusCode,
    responseBody: jsonEncode({
      'results': [
        if (status != null)
          for (final command in sent)
            {'commandId': command.id, 'status': status},
      ],
      'scopes': <Object>[],
      'removedScopes': [
        for (final scopeId in removedScopeIds)
          {'scopeId': scopeId, 'removedByOwnAccount': false},
      ],
      'coversAllScopes': true,
      'token': tokenOf(const {}),
      'hasMore': false,
      'serverTime': 2,
    }),
    isReceived: isReceived,
    failure: failure,
  );

  Matcher reports(String commandId) => throwsA(
    isA<StateError>().having(
      (error) => error.message,
      'message',
      allOf(
        contains('device a'),
        contains(commandId),
        contains('set'),
        contains('shoppingItem'),
        contains('record of $commandId'),
      ),
    ),
  );

  List<String> openIds() => [
    for (final command in ledger.openCommands) command.id,
  ];

  test('observe_CommandVanishesWithoutResult_Reports', () {
    ledger.observe([_command('lost'), _command('kept')]);

    expect(() => ledger.observe([_command('kept')]), reports('lost'));
  });

  test('observe_CommandVanishesAfterFailedResult_Reports', () {
    final command = _command('failed');
    ledger.observe([command]);
    exchange(sent: [command], status: 'failed');

    expect(() => ledger.observe([]), reports('failed'));
  });

  group('parked command', () {
    final parked = _command('parked');
    final other = _command('other');

    setUp(() {
      ledger.observe([parked, other]);
      for (var hour = 0; hour < 5; hour++) {
        exchange(
          failure: failureOf({
            'id': parked.id,
            'kind': parked.kind,
            'scopeId': parked.scopeId,
            'dataType': parked.dataType,
            'recordId': parked.recordId,
            'time': parked.time,
          }, hour: hour),
        );
      }
    });

    test('observe_ParkedCommandVanishes_KeepsTheOther', () {
      ledger.observe([other]);

      expect(openIds(), ['other']);
    });

    test('observe_ParkedCommandStillQueued_Reports', () {
      expect(
        () => ledger.observe([parked, other]),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(contains('parked'), contains('had to be parked')),
          ),
        ),
      );
    });

    test('observe_AnotherCommandVanishes_Reports', () {
      expect(() => ledger.observe([]), reports('other'));
    });
  });

  test('observe_CommandStaysAfterFailedResult_StaysOpen', () {
    final command = _command('failed');
    ledger.observe([command]);
    exchange(sent: [command], status: 'failed');

    ledger.observe([command]);

    expect(openIds(), ['failed']);
  });

  for (final status in ['applied', 'ignored', 'rejected']) {
    test('observe_CommandVanishesAfterResult_${status}_EndsCommand', () {
      final command = _command('answered');
      final waiting = _command('waiting');
      ledger.observe([command, waiting]);
      exchange(sent: [command], status: status);

      ledger.observe([waiting]);

      expect(openIds(), ['waiting']);
    });
  }

  test('observe_CommandStaysAfterFinalResult_Reports', () {
    final command = _command('answered');
    ledger.observe([command]);
    exchange(sent: [command], status: 'applied');

    expect(() => ledger.observe([command]), reports('answered'));
  });

  test('observe_CommandStaysAfterLostResult_StaysOpen', () {
    final command = _command('unanswered');
    ledger.observe([command]);
    exchange(sent: [command], status: 'applied', isReceived: false);

    ledger.observe([command]);

    expect(openIds(), ['unanswered']);
  });

  test('observe_CommandVanishesAfterLostResult_Reports', () {
    final command = _command('unanswered');
    ledger.observe([command]);
    exchange(sent: [command], status: 'applied', isReceived: false);

    expect(() => ledger.observe([]), reports('unanswered'));
  });

  test('observe_ScopeRemovedInLostAnswer_Reports', () {
    ledger.observe([_command('lost', scopeId: 'removed scope')]);
    exchange(removedScopeIds: ['removed scope'], isReceived: false);

    expect(() => ledger.observe([]), reports('lost'));
  });

  test('observe_ScopeRemoved_EndsOnlyCommandsOfThisScope', () {
    final command = _command('removed', scopeId: 'removed scope');
    final other = _command('other');
    ledger.observe([command, other]);
    exchange(removedScopeIds: ['removed scope']);

    ledger.observe([other]);

    expect(openIds(), ['other']);
    expect(() => ledger.observe([]), reports('other'));
  });

  test('observe_ScopeRemovedForAnotherDevice_Reports', () {
    ledger.observe([_command('lost', scopeId: 'removed scope')]);
    exchange(deviceName: 'device b', removedScopeIds: ['removed scope']);

    expect(() => ledger.observe([]), reports('lost'));
  });

  test('observe_ScopeRemovedBeforeCommandWasQueued_Reports', () {
    exchange(removedScopeIds: ['removed scope']);
    ledger.observe([_command('lost', scopeId: 'removed scope')]);

    expect(() => ledger.observe([]), reports('lost'));
  });

  test('observe_CommandReturnsAfterItsEnd_Reports', () {
    final command = _command('returned');
    ledger.observe([command]);
    ledger.observeWithdrawal([], withdrawnIds: ['returned']);

    expect(() => ledger.observe([command]), reports('returned'));
  });

  test('observe_SentCommandNeverQueued_Reports', () {
    exchange(sent: [_command('unknown')], status: 'applied');

    expect(() => ledger.observe([]), reports('unknown'));
  });

  test('observeWithdrawal_CommandNeverSent_EndsCommand', () {
    final kept = _command('kept');
    ledger.observe([_command('withdrawn'), kept]);

    ledger.observeWithdrawal([kept], withdrawnIds: ['withdrawn']);

    expect(openIds(), ['kept']);
  });

  test('observeWithdrawal_OtherUnsentCommandVanishes_Reports', () {
    ledger.observe([_command('withdrawn'), _command('unrelated')]);

    expect(
      () => ledger.observeWithdrawal([], withdrawnIds: ['withdrawn']),
      reports('unrelated'),
    );
  });

  test('observeWithdrawal_CommandSentWithoutAnswer_Reports', () {
    final command = _command('sent');
    ledger.observe([command]);
    exchange(sent: [command], statusCode: 503);

    expect(
      () => ledger.observeWithdrawal([], withdrawnIds: ['sent']),
      reports('sent'),
    );
  });

  test('observeWithdrawal_CommandSentWithLostAnswer_Reports', () {
    final command = _command('sent');
    ledger.observe([command]);
    exchange(sent: [command], status: 'applied', isReceived: false);

    expect(
      () => ledger.observeWithdrawal([], withdrawnIds: ['sent']),
      reports('sent'),
    );
  });

  test('observe_CommandSentAfterItsWithdrawal_Reports', () {
    final command = _command('withdrawn');
    ledger.observe([command]);
    ledger.observeWithdrawal([], withdrawnIds: ['withdrawn']);
    exchange(sent: [command], isReceived: false);

    expect(() => ledger.observe([]), reports('withdrawn'));
  });

  test('observeSignOut_OpenCommands_EndsAll', () {
    final command = _command('wiped');
    ledger.observe([command]);

    ledger.observeSignOut();
    ledger.observe([]);

    expect(openIds(), isEmpty);
    expect(() => ledger.observe([command]), reports('wiped'));
  });
}
