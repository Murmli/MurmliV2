import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/run_state.dart';

void main() {
  late Directory directory;

  setUp(() => directory = Directory.systemTemp.createTempSync('run_state'));
  tearDown(() => directory.deleteSync(recursive: true));

  RunState fullState() => RunState(
    launcher: (pid: 11, startedAt: '134000000000000001', name: 'dartvm'),
    processes: {
      ProcessRole.environment: (
        pid: 12,
        startedAt: '134000000000000002',
        name: 'dotnet',
      ),
      ProcessRole.testHost: (
        pid: 13,
        startedAt: '134000000000000003',
        name: 'Murmli.Backend.Api.Tests',
      ),
    },
    containersBefore: ['0123456789ab'],
    containerIds: ['ba9876543210'],
    sessionId: '0f8fad5b-d9cb-469f-a165-70867728950e',
  );

  RunStateFile stateFile() => RunStateFile('${directory.path}/run.json');

  test('a written state is read back and leaves no other file', () {
    stateFile()
      ..write(fullState())
      ..write(fullState());

    final read = RunState.parse(File(stateFile().path).readAsStringSync());

    expect(read?.toJson(), fullState().toJson());
    expect(RunStateFile.all(directory).map((file) => file.path), hasLength(1));
    expect(directory.listSync(), hasLength(1));
  });

  test('a deleted state is not listed', () {
    stateFile()
      ..write(fullState())
      ..delete();

    expect(RunStateFile.all(directory), isEmpty);
  });

  test('a truncated file is read as nothing', () {
    final source = jsonEncode(fullState().toJson());

    expect(RunState.parse(source.substring(0, source.length - 10)), isNull);
  });

  for (final (description, change) in [
    ('another shape', (Map<String, Object?> json) => json..['extra'] = 1),
    (
      'a missing field',
      (Map<String, Object?> json) => json..remove('containerIds'),
    ),
    (
      'an entry without start time',
      (Map<String, Object?> json) => json
        ..['processes'] = {
          'environment': {'pid': 12, 'name': 'dotnet'},
        },
    ),
    (
      'an unknown role',
      (Map<String, Object?> json) => json
        ..['processes'] = {
          'shell': {'pid': 12, 'startedAt': '1', 'name': 'sh'},
        },
    ),
    (
      'a container id that is an option',
      (Map<String, Object?> json) => json..['containerIds'] = ['--all'],
    ),
    (
      'a session that is no UUID',
      (Map<String, Object?> json) => json..['sessionId'] = 'mine',
    ),
  ]) {
    test('$description makes the whole state unreadable', () {
      final json =
          jsonDecode(jsonEncode(fullState().toJson())) as Map<String, Object?>;

      expect(RunState.parse(jsonEncode(change(json))), isNull);
    });
  }
}
