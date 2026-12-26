import 'dart:convert';

import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

import '../checks/recorded_exchanges.dart';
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
      'token': tokenOf(const {}),
      'hasMore': false,
      'serverTime': 2,
    }),
    isReceived: true,
  );

  List<(String, SyncResultStatus, SyncRejectionReason?)> recordedResults() => [
    for (final exchange in book.exchanges)
      for (final result in exchange.response!.results)
        (result.command.recordId, result.status, result.reason),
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
      ('record of first', SyncResultStatus.applied, null),
      (
        'record of second',
        SyncResultStatus.rejected,
        SyncRejectionReason.noAccess,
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
      ('record of first', SyncResultStatus.applied, null),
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

  Matcher throwsNaming(List<String> texts) => throwsA(
    isA<StateError>().having(
      (error) => error.message,
      'message',
      allOf([for (final text in texts) contains(text)]),
    ),
  );

  test('record_AlreadyProcessed_YieldsOriginalDecision', () {
    record(
      commandIds: ['first'],
      results: [
        {'commandId': 'first', 'status': 'rejected', 'reason': 'limitExceeded'},
      ],
    );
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

    const decision = (
      'record of first',
      SyncResultStatus.rejected,
      SyncRejectionReason.limitExceeded,
    );
    expect(recordedResults(), [decision, decision]);
  });

  for (final status in ['applied', 'ignored', 'rejected', 'failed']) {
    test('record_FinallyAnsweredCommandIsNow_${status}_Throws', () {
      record(
        commandIds: ['first'],
        results: [
          {'commandId': 'first', 'status': 'applied'},
        ],
      );

      expect(
        () => record(
          commandIds: ['first'],
          results: [
            {'commandId': 'first', 'status': status},
          ],
        ),
        throwsNaming(['first', status]),
      );
    });
  }

  for (final status in ['failed', 'accepted']) {
    test('record_AlreadyProcessedAfterOnly_${status}_Throws', () {
      record(
        commandIds: ['first'],
        results: [
          {'commandId': 'first', 'status': status},
        ],
      );

      expect(
        () => record(
          commandIds: ['first'],
          results: [
            {
              'commandId': 'first',
              'status': 'alreadyProcessed',
              'original': {'status': 'applied'},
            },
          ],
        ),
        throwsNaming(['first', 'never']),
      );
    });

    test('record_FinalResultAfter_${status}_IsKept', () {
      for (final result in [status, 'applied']) {
        record(
          commandIds: ['first'],
          results: [
            {'commandId': 'first', 'status': result},
          ],
        );
      }

      expect(recordedResults().last.$2, SyncResultStatus.applied);
    });
  }

  test('record_StatusOtherThan200_KeepsCommandsWithoutResponse', () {
    book.record(
      deviceName: 'device a',
      request: {
        'dataTypes': ['shoppingItem'],
        'commands': [_command('first')],
      },
      statusCode: 503,
      responseBody: 'Service Unavailable',
      isReceived: true,
    );

    final exchange = book.exchanges.single;
    expect(exchange.commands.single.id, 'first');
    expect(exchange.response, isNull);
  });

  test('noteClockJump_AppliedDeletions_OnlyThoseOfListsStayDecided', () {
    final deletions = [
      listCommand('delete list', kind: 'delete'),
      itemCommand('delete item', kind: 'delete'),
    ];
    final recorder = ExchangeRecorder()
      ..record(commands: deletions)
      ..book.noteClockJump();
    void repeat(Json deletion) => recorder.record(
      commands: [deletion],
      results: [repeatedResultOf(deletion, 'applied')],
    );

    expect(() => repeat(deletions.first), returnsNormally);
    expect(
      () => repeat(deletions.last),
      throwsNaming(['delete item', 'had to forget it']),
    );
  });
}
