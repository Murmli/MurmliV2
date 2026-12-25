import 'dart:convert';

import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sync_book.dart';

Map<String, Object?> _command(String id) => {
  'id': id,
  'kind': 'set',
  'scopeId': 'scope',
  'dataType': 'shoppingItem',
  'recordId': 'record of $id',
  'time': 1,
  'fields': {'name': 'Milk'},
};

void main() {
  late SyncBook book;

  setUp(() => book = SyncBook());

  void record({
    required List<String> commandIds,
    required List<Map<String, Object?>> results,
  }) => book.record(
    deviceName: 'device a',
    request: {
      'token': 'request token',
      'dataTypes': ['shoppingItem'],
      'commands': commandIds.map(_command).toList(),
    },
    statusCode: 200,
    responseBody: jsonEncode({
      'results': results,
      'scopes': <Object>[],
      'removedScopes': <Object>[],
      'coversAllScopes': true,
      'token': 'response token',
      'hasMore': false,
      'serverTime': 2,
    }),
  );

  List<(String, SyncResultStatus, SyncRejectionReason?, bool)>
  recordedResults() => [
    for (final exchange in book.exchanges)
      for (final result in exchange.response!.results)
        (
          result.command.recordId,
          result.status,
          result.reason,
          result.isRepetition,
        ),
  ];

  test('record_ResultPerCommand_AssignsEachResultToItsCommand', () {
    record(
      commandIds: ['first', 'second'],
      results: [
        {'commandId': 'first', 'status': 'applied'},
        {'commandId': 'second', 'status': 'rejected', 'reason': 'noAccess'},
      ],
    );

    expect(recordedResults(), [
      ('record of first', SyncResultStatus.applied, null, false),
      (
        'record of second',
        SyncResultStatus.rejected,
        SyncRejectionReason.noAccess,
        false,
      ),
    ]);
  });

  test('record_FewerResultsThanCommands_KeepsEverySentCommand', () {
    record(
      commandIds: ['first', 'second'],
      results: [
        {'commandId': 'first', 'status': 'applied'},
      ],
    );

    expect(recordedResults(), [
      ('record of first', SyncResultStatus.applied, null, false),
    ]);
    expect(book.exchanges.single.commands.map((command) => command.id), [
      'first',
      'second',
    ]);
  });

  test('record_ResultOfAnotherCommand_ThrowsWithBothIds', () {
    expect(
      () => record(
        commandIds: ['first', 'second'],
        results: [
          {'commandId': 'second', 'status': 'applied'},
        ],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          allOf(contains('first'), contains('second')),
        ),
      ),
    );
  });

  test('record_MoreResultsThanCommands_ThrowsWithSurplusId', () {
    expect(
      () => record(
        commandIds: ['first'],
        results: [
          {'commandId': 'first', 'status': 'applied'},
          {'commandId': 'surplus', 'status': 'applied'},
        ],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('surplus'),
        ),
      ),
    );
  });

  test('record_AlreadyProcessed_YieldsOriginalDecisionAsRepetition', () {
    record(
      commandIds: ['first'],
      results: [
        {
          'commandId': 'first',
          'status': 'alreadyProcessed',
          'original': {'status': 'rejected', 'reason': 'limitExceeded'},
        },
      ],
    );

    expect(recordedResults(), [
      (
        'record of first',
        SyncResultStatus.rejected,
        SyncRejectionReason.limitExceeded,
        true,
      ),
    ]);
  });

  test('record_StatusOtherThan200_KeepsCommandsWithoutResponse', () {
    book.record(
      deviceName: 'device a',
      request: {
        'dataTypes': ['shoppingItem'],
        'commands': [_command('first')],
      },
      statusCode: 503,
      responseBody: 'Service Unavailable',
    );

    final exchange = book.exchanges.single;
    expect(exchange.commands.single.id, 'first');
    expect(exchange.response, isNull);
  });
}
