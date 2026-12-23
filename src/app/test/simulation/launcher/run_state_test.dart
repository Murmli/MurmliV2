import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/processes.dart';
import '../../../tool/sync_simulation/run_state.dart';

void main() {
  late Directory directory;

  setUp(() => directory = Directory.systemTemp.createTempSync('run_state'));
  tearDown(() => directory.deleteSync(recursive: true));

  const launcher = (pid: 11, startedAt: '134000000000000001', mark: 'dartvm');

  RunState fullState() => RunState(
    launcher: launcher,
    starting: ProcessRole.flutter,
    processes: {
      ProcessRole.environment: (
        pid: 12,
        startedAt: '134000000000000002',
        mark: 'dotnet',
      ),
      ProcessRole.testHost: (
        pid: 13,
        startedAt: '134000000000000003',
        mark: 'Murmli.Backend.Api.Tests',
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
          'environment': {'pid': 12, 'mark': 'dotnet'},
        },
    ),
    (
      'an unknown role',
      (Map<String, Object?> json) => json
        ..['processes'] = {
          'shell': {'pid': 12, 'startedAt': '1', 'mark': 'sh'},
        },
    ),
    (
      'an unknown role that is starting',
      (Map<String, Object?> json) => json..['starting'] = 'shell',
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

  test('a gone file is read as nothing', () {
    expect(stateFile().read(), isNull);
  });

  test('a read state comes with the time of its last write', () {
    File(stateFile().path).writeAsStringSync('state');
    File(stateFile().path).setLastModifiedSync(DateTime(2026, 5, 4, 3, 2, 1));

    final read = stateFile().read();

    expect(read?.source, 'state');
    expect(read?.written, DateTime(2026, 5, 4, 3, 2, 1));
  });

  test('a file that was set aside is kept and no longer listed', () {
    File(stateFile().path).writeAsStringSync('damaged');

    final damaged = stateFile().setAside();

    expect(damaged, '${stateFile().path}.damaged');
    expect(File(damaged).readAsStringSync(), 'damaged');
    expect(RunStateFile.all(directory), isEmpty);
  });

  group('a file another process has open', () {
    Future<Process> holdOpen(Duration duration) async {
      final holder = await Process.start('powershell.exe', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        "\$stream = [IO.File]::Open('${stateFile().path}', 'Open', 'Read', "
            "'Read'); 'open'; "
            'Start-Sleep -Milliseconds ${duration.inMilliseconds}; '
            r'$stream.Dispose()',
      ]);
      await holder.stdout.first;
      return holder;
    }

    test('for a moment is still replaced and deleted', () async {
      stateFile().write(fullState());
      var holder = await holdOpen(const Duration(milliseconds: 300));

      stateFile().write(fullState()..starting = null);
      await holder.exitCode;
      holder = await holdOpen(const Duration(milliseconds: 300));
      stateFile().delete();
      await holder.exitCode;

      expect(stateFile().read(), isNull);
    }, testOn: 'windows');

    test('for longer than the retries fails', () async {
      stateFile().write(fullState());
      final holder = await holdOpen(const Duration(seconds: 4));

      expect(stateFile().delete, throwsA(isA<PathAccessException>()));
      await holder.exitCode;
    }, testOn: 'windows');
  });

  group('selectLeftovers', () {
    final recorded = fullState().processes;
    final environment = recorded[ProcessRole.environment]!;
    final testHost = recorded[ProcessRole.testHost]!;

    test('a live launcher keeps its run from being selected', () {
      final leftovers = selectLeftovers(
        fullState(),
        alive: {launcher, environment, testHost},
      );

      expect(leftovers, isNull);
    });

    test('a dead launcher leaves the processes that still match', () {
      final leftovers = selectLeftovers(fullState(), alive: {testHost});

      expect(leftovers, {ProcessRole.testHost: testHost});
    });

    for (final (description, other) in [
      (
        'another start time',
        (
          pid: environment.pid,
          startedAt: '134000000000000009',
          mark: environment.mark,
        ),
      ),
      (
        'another mark',
        (pid: environment.pid, startedAt: environment.startedAt, mark: 'code'),
      ),
    ]) {
      test('a reused id with $description is not selected', () {
        final leftovers = selectLeftovers(fullState(), alive: {other});

        expect(leftovers, isEmpty);
      });
    }

    test('a Linux process is found after its name changed, not after a '
        'reboot', () {
      ProcStat stat(String name) => readProcStat(
        '12 ($name) S 1 12 12 0 -1 4194304 1 0 0 0 0 0 0 0 20 0 1 0 987654 '
        '1000 100',
      );
      final recordedAsShell = linuxIdentity(12, stat('bash'), bootId: 'first');
      final state = RunState(
        launcher: launcher,
        processes: {ProcessRole.flutter: recordedAsShell},
      );

      expect(
        selectLeftovers(
          state,
          alive: {linuxIdentity(12, stat('dart'), bootId: 'first')},
        ),
        {ProcessRole.flutter: recordedAsShell},
      );
      expect(
        selectLeftovers(
          state,
          alive: {linuxIdentity(12, stat('bash'), bootId: 'second')},
        ),
        isEmpty,
      );
    });

    test('a launcher id that another process holds by now is dead', () {
      final leftovers = selectLeftovers(
        fullState(),
        alive: {
          (pid: launcher.pid, startedAt: '134000000000000009', mark: 'dartvm'),
          environment,
        },
      );

      expect(leftovers, {ProcessRole.environment: environment});
    });
  });
}
