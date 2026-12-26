import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/processes.dart';
import '../../../tool/sync_simulation/run_state.dart';
import '../../../tool/sync_simulation/simulation_run.dart';

void main() {
  late Directory directory;
  late RunStateFile file;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('simulation_run');
    file = RunStateFile('${directory.path}/run.json');
  });
  tearDown(() => directory.deleteSync(recursive: true));

  Future<ProcessIdentity> identityOf(int processId) async =>
      (await readProcessIdentities([processId])).single;

  ProcessIdentity earlierHolder(ProcessIdentity identity) =>
      (pid: identity.pid, startedAt: '1', mark: identity.mark);

  Future<Process> startSleep() async {
    final process = await Process.start('sleep', ['60']);
    addTearDown(() => process.kill(ProcessSignal.sigkill));
    return process;
  }

  /// A process whose parent has ended and that carries the marker of
  /// [launcher]. macOS shows no environment of system programs like `sleep`.
  Future<ProcessIdentity> startOrphan(ProcessIdentity launcher) async {
    final script = File('${directory.path}/orphan.dart')
      ..writeAsStringSync('''
import 'dart:io';

Future<void> main() async {
  print(pid);
  await Future<void>.delayed(const Duration(minutes: 1));
}
''');
    final shell = await Process.start('sh', [
      '-c',
      r'"$0" "$1" &',
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/dart-sdk/bin/dart',
      script.path,
    ], environment: runMarker(launcher));
    final processId = int.parse(
      await shell.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first,
    );
    final orphan = await identityOf(processId);
    addTearDown(() async {
      if ((await readProcessIdentities([processId])).contains(orphan)) {
        Process.killPid(processId, ProcessSignal.sigkill);
      }
    });
    await shell.exitCode;
    return orphan;
  }

  group('stopLeftovers', () {
    test('the run of a live launcher is left alone', () async {
      file.write(RunState(launcher: await identityOf(pid)));

      expect(await stopLeftovers(directory, log: printOnFailure), isTrue);
      expect(File(file.path).existsSync(), isTrue);
    });

    test('a damaged state is set aside', () async {
      File(file.path).writeAsStringSync('{');

      expect(await stopLeftovers(directory, log: printOnFailure), isTrue);
      expect(directory.listSync().map((entry) => entry.path), [
        '${file.path}.damaged',
      ]);
    });

    test('the state of a dead launcher that left nothing is deleted', () async {
      file.write(RunState(launcher: earlierHolder(await identityOf(pid))));

      expect(await stopLeftovers(directory, log: printOnFailure), isTrue);
      expect(directory.listSync(), isEmpty);
    });

    test('a process of a dead launcher is ended, a new holder of a recorded id '
        'is not', () async {
      final left = await identityOf((await startSleep()).pid);
      final unrelated = await identityOf((await startSleep()).pid);
      file.write(
        RunState(
          launcher: earlierHolder(await identityOf(pid)),
          processes: {
            ProcessRole.build: left,
            ProcessRole.flutter: earlierHolder(unrelated),
          },
        ),
      );

      expect(await stopLeftovers(directory, log: printOnFailure), isTrue);
      expect(await readProcessIdentities([left.pid, unrelated.pid]), {
        unrelated,
      });
      expect(directory.listSync(), isEmpty);
    }, testOn: 'mac-os || linux');

    test('what an ended process of a dead launcher left is ended, that of '
        'another launcher is not', () async {
      final own = await identityOf(pid);
      final launcher = earlierHolder(own);
      final left = await startOrphan(launcher);
      final unrelated = await startOrphan((
        pid: own.pid,
        startedAt: '2',
        mark: own.mark,
      ));
      file.write(RunState(launcher: launcher));

      expect(await stopLeftovers(directory, log: printOnFailure), isTrue);
      expect(await readProcessIdentities([left.pid, unrelated.pid]), {
        unrelated,
      });
      expect(File(file.path).existsSync(), isFalse);
    }, testOn: 'mac-os || linux');
  });

  test('a started process carries the marker of the run', () async {
    final run = await SimulationRun.begin(file, log: printOnFailure);
    final lines = <String>[];
    final child = await run.start(
      ProcessRole.build,
      'sh',
      ['-c', r'echo "$GIVEN $SYNC_SIMULATION_RUN"; sleep 1'],
      workingDirectory: directory.path,
      environment: {'GIVEN': 'given'},
      onLine: lines.add,
    );
    await child.drain();

    expect(await run.stop(), isTrue);
    expect(lines, ['given ${runMarker(await identityOf(pid)).values.single}']);
  }, testOn: 'mac-os || linux');

  test('a stop that leaves something unknown keeps the state', () async {
    final state = RunState(launcher: await identityOf(pid));
    file.write(state);

    final stopped = await stopRecorded(
      state,
      file,
      log: printOnFailure,
      unknown: ['Process left: build'],
    );

    expect(stopped, isFalse);
    expect(File(file.path).existsSync(), isTrue);
  });
}
