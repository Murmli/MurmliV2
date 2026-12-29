import 'dart:convert';
import 'dart:io';

import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../checks/recorded_exchanges.dart';
import '../../environment/accounts/simulated_user.dart';
import '../../environment/simulation_environment.dart';
import '../../notes/note_labels.dart';
import '../../simulated_device_setup.dart';
import 'random_server_event.dart';
import 'server_events.dart';

RandomServerEvent _event({int kind = 0, int target = 0, int content = 0}) =>
    (occurrence: 0, kind: kind, target: target, content: content, user: 0);

/// Picks [kind] as soon as there is a target.
RandomServerEvent _eventOf(
  ServerEventKind kind, {
  int target = 0,
  int content = 0,
}) => _event(kind: kind.index, target: target, content: content);

void main() {
  late ExchangeRecorder recorder;
  late NoteLabels labels;
  late SimulatedUser user;

  setUp(() {
    recorder = ExchangeRecorder();
    labels = NoteLabels();
    user = SimulatedUser(defaultUserName);
  });

  ServerEvents eventsControlledAt(Uri controlUrl) {
    final events = ServerEvents(
      environment: SimulationEnvironment(
        apiUrls: [unusedAddress],
        controlUrl: controlUrl,
      ),
      clock: clockControlledAt(controlUrl),
      book: recorder.book,
      user: user,
      labels: labels,
    );
    recorder.record(scopes: [personalBlock()]);
    return events..readAnswers();
  }

  void labelNote(String noteId) => labels.register(noteId, labels.takeNumber());

  void answerWithNote(String noteId, {bool isReceived = true}) =>
      recorder.record(
        scopes: [
          personalBlock(
            records: [
              {
                'dataType': 'testNote',
                'id': noteId,
                'fields': <String, Object?>{},
              },
            ],
          ),
        ],
        isReceived: isReceived,
      );

  group('plan', () {
    late ServerEvents events;

    setUp(() => events = eventsControlledAt(unusedAddress));

    test('the first event of a run creates a labeled note, a later one can '
        'hit it', () {
      final creation = events.plan(_event(kind: 5))!;

      expect(creation.kind, ServerEventKind.createNote);
      expect(creation.description, 'create note 1');
      expect(creation.command.kind, 'create');
      expect(creation.command.scopeId, personalScopeId);
      expect(creation.command.time, simulationStart.millisecondsSinceEpoch);
      expect(creation.command.fields, {'title': 'Note 1 from the server'});
      expect(labels.noteIds, [creation.command.recordId]);

      final deletion = events.plan(_eventOf(ServerEventKind.deleteNote))!;
      expect(deletion.description, 'delete note 1');
      expect(deletion.command.recordId, creation.command.recordId);
      expect(deletion.command.fields, isNull);
    });

    test('some creations carry a style', () {
      final fields = events.plan(_event(content: 1))!.command.fields;

      expect(fields, containsPair('color', 'red'));
      expect(fields, containsPair('weight', null));
    });

    test('a change names only its own fields', () {
      labelNote('note');
      answerWithNote('note');
      events.readAnswers();
      Map<String, Object?>? fieldsOf(ServerEventKind kind, {int content = 0}) =>
          events.plan(_eventOf(kind, content: content))!.command.fields;

      expect(fieldsOf(ServerEventKind.changeNoteTitle), {
        'title': 'Note 1 changed by the server 1',
      });
      expect(fieldsOf(ServerEventKind.changeNoteStyle), {
        'color': 'red',
        'weight': null,
      });
      expect(fieldsOf(ServerEventKind.changeNotePinned), {'pinned': true});
      expect(fieldsOf(ServerEventKind.changeNotePinned, content: 1), {
        'pinned': false,
      });
      expect(fieldsOf(ServerEventKind.changeNoteTitleAndPinned), {
        'title': 'Note 1 changed by the server 2',
        'pinned': true,
      });
    });

    test('targets are the notes answers named, also lost ones and ones '
        'deleted since, in the order of their creation', () {
      ['first', 'unsent', 'second'].forEach(labelNote);
      answerWithNote('second', isReceived: false);
      answerWithNote('first');
      recorder.record(
        scopes: [
          {
            ...personalBlock(),
            'deletedRecords': [
              {'dataType': 'testNote', 'id': 'first'},
            ],
          },
        ],
      );
      List<String> targets() => [
        for (var target = 0; target < 2; target++)
          events
              .plan(_eventOf(ServerEventKind.deleteNote, target: target))!
              .command
              .recordId,
      ];

      events.readAnswers();
      expect(targets(), ['first', 'second']);
    });

    test('answers to other users and from before are left out', () {
      ['former', 'other'].forEach(labelNote);
      answerWithNote('former');
      final events = eventsControlledAt(unusedAddress);
      recorder.record(
        userName: 'user 2',
        scopes: [
          personalBlock(
            scopeId: 'other scope',
            records: [
              {
                'dataType': 'testNote',
                'id': 'other',
                'fields': <String, Object?>{},
              },
            ],
          ),
        ],
      );
      events.readAnswers();

      final event = events.plan(_eventOf(ServerEventKind.deleteNote))!;
      expect(event.kind, ServerEventKind.createNote);
      expect(event.command.scopeId, personalScopeId);
    });

    test('the server creates at most ten notes', () {
      for (var count = 0; count < 10; count++) {
        expect(events.plan(_event())!.kind, ServerEventKind.createNote);
      }

      expect(events.plan(_event())!.kind, isNot(ServerEventKind.createNote));
    });
  });

  group('run', () {
    Future<ServerEvents> eventsAnsweredWith(
      Json answer, {
      List<Object?>? requests,
    }) async => eventsControlledAt(
      addressOf(
        await serveOnLoopback((path, body) {
          requests?.addAll([path, jsonDecode(body)]);
          return jsonEncode(answer);
        }),
      ),
    );

    for (final status in [SyncResultStatus.applied, SyncResultStatus.ignored]) {
      test('a write that is ${status.name} returns its result', () async {
        final requests = <Object?>[];
        final events = await eventsAnsweredWith({
          'status': status.name,
          'reason': null,
          'cause': null,
        }, requests: requests);
        final event = events.plan(_event())!;

        final result = await events.run(event);

        expect(result.command, event.command);
        expect(result.status, status);
        expect(requests, [
          '/server-writes',
          {
            'subject': user.subject,
            'command': {
              'kind': 'create',
              'scopeId': personalScopeId,
              'dataType': 'testNote',
              'recordId': event.command.recordId,
              'fields': {'title': 'Note 1 from the server'},
            },
          },
        ]);
      });
    }

    test('a rejected write fails with its description and reason', () async {
      final events = await eventsAnsweredWith({
        'status': 'rejected',
        'reason': 'limitExceeded',
        'cause': null,
      });

      await expectLater(
        events.run(events.plan(_event())!),
        throwsA(
          isA<TestFailure>().having(
            (failure) => failure.message,
            'message',
            allOf(
              contains('create note 1'),
              contains('rejected limitExceeded'),
            ),
          ),
        ),
      );
    });

    test('an answer without a write fails', () async {
      final server = await serveOnLoopback((_, _) => '{}');
      final events = eventsControlledAt(addressOf(server));

      await expectLater(
        events.run(events.plan(_event())!),
        throwsFormatException,
      );
    });

    test('a status other than 200 fails', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        request.response.statusCode = HttpStatus.noContent;
        await request.response.close();
      });
      final events = eventsControlledAt(addressOf(server));

      await expectLater(
        events.run(events.plan(_event())!),
        throwsA(isA<DioException>()),
      );
    });
  });
}
