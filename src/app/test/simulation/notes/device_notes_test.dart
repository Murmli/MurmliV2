import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/authentication.dart';
import '../checks/recorded_exchanges.dart';
import '../device/simulated_device.dart';
import '../environment/loopback_guard.dart';
import '../environment/routed_secure_storage.dart';
import '../simulated_device_setup.dart';
import 'device_notes.dart';
import 'note_data_type.dart';
import 'note_row.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SimulatedDevice device;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues(RoutedSecureStorage());
  });

  /// The device knows one pinned note from the server.
  setUp(() async {
    final guard = LoopbackGuard();
    HttpOverrides.global = LoopbackOnlyHttpOverrides(guard);
    addTearDown(() => HttpOverrides.global = null);
    final api = await serveOnLoopback(
      (path, body) => jsonEncode(
        path == '/v1/sync'
            ? {
                ...jsonDecode(syncResponseWith([])) as Json,
                'scopes': [
                  personalBlock(
                    records: [
                      {
                        'dataType': 'testNote',
                        'id': 'note',
                        'fields': {
                          'title': 'Note',
                          'color': 'red',
                          'weight': 2,
                          'pinned': true,
                        },
                      },
                    ],
                    fullState: true,
                  ),
                ],
              }
            : {'id': accountId},
      ),
    );
    device = await bootDevice(guard: guard, apiUrls: [addressOf(api)]);
    await device.signIn(signInEmail);
    await device.synchronize();
  });

  Future<NoteRow> readNote() async =>
      (await readNotes(device.database))
          .singleWhere((note) => note.id == 'note');

  Future<List<Object?>> queuedCommands() async => [
    for (final command
        in await device.database.select(device.database.syncCommands).get())
      [
        command.kind,
        command.scopeId,
        command.fields == null ? null : jsonDecode(command.fields!),
      ],
  ];

  test('every change queues one command and shows at once', () async {
    await device.notes.create('Plain');
    await device.notes.create('Styled', style: (color: null, weight: 0.5));
    await device.notes.changeTitle(await readNote(), 'New');
    await device.notes.changeStyle(await readNote(), (color: null, weight: 2));

    expect(await readNote(), (
      id: 'note',
      scopeId: personalScopeId,
      title: 'New',
      style: (color: null, weight: 2.0),
      pinned: true,
    ));

    await device.notes.delete(await readNote());

    expect(
      (await readNotes(device.database)).map((note) => note.title),
      unorderedEquals(['Plain', 'Styled']),
    );
    expect(await queuedCommands(), [
      [
        'create',
        personalScopeId,
        {'title': 'Plain'},
      ],
      [
        'create',
        personalScopeId,
        {'title': 'Styled', 'color': null, 'weight': 0.5},
      ],
      [
        'setFields',
        personalScopeId,
        {'title': 'New'},
      ],
      [
        'setFields',
        personalScopeId,
        {'color': null, 'weight': 2.0},
      ],
      ['delete', personalScopeId, null],
    ]);
  });

  test('a restart keeps the notes and a sign-out removes them', () async {
    await device.notes.create('Own');

    await device.restart();
    expect(await readNotes(device.database), hasLength(2));

    await device.signOut();
    expect(await readNotes(device.database), isEmpty);
  });

  test('a note stays possible until its deletion is answered', () async {
    expect(await readPossibleNoteIds(device.database), hasLength(1));

    await device.notes.create('Own');
    expect(await readPossibleNoteIds(device.database), hasLength(2));

    await device.notes.delete(await readNote());
    expect(await readNotes(device.database), hasLength(1));
    expect(await readPossibleNoteIds(device.database), hasLength(2));
  });
}
