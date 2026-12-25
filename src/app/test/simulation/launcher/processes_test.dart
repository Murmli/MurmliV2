import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/processes.dart';
import '../../../tool/sync_simulation/run_state.dart';

void main() {
  group('readProcStat', () {
    test('a name with a space and a closing bracket shifts no field', () {
      final stat = readProcStat(
        '4711 (tmux: a) b) S 42 4711 4711 0 -1 4194304 1 0 0 0 0 0 0 0 20 0 '
        '1 0 987654 1000 100',
      );

      expect(stat.parentPid, 42);
      expect(stat.startedAt, '987654');
    });
  });

  group('readPsRow', () {
    for (final (description, line, expected) in [
      (
        'a path with spaces is read whole',
        '15832 95586 Fri Dec 25 20:25:00 2026     /Applications/My App/a  b',
        (
          pid: 15832,
          parentPid: 95586,
          startedAt: '1798230300',
          program: '/Applications/My App/a  b',
        ),
      ),
      (
        'a day with one digit is read',
        '  335     1 Wed Apr  1 08:49:38 2026     /usr/libexec/logd',
        (
          pid: 335,
          parentPid: 1,
          startedAt: '1775033378',
          program: '/usr/libexec/logd',
        ),
      ),
      (
        'a start in 1970 is read',
        '    1     0 Thu Jan  1 00:00:07 1970     /sbin/launchd',
        (pid: 1, parentPid: 0, startedAt: '7', program: '/sbin/launchd'),
      ),
    ]) {
      test(description, () {
        expect(readPsRow(line), expected);
      });
    }
  });

  group('isTestHost', () {
    for (final commandLine in [
      ['/x/Murmli.Backend.Api.Tests', '--server', 'dotnettestcli'],
      ['dotnet', '/x/Murmli.Backend.Api.Tests.dll', '--server'],
      ['/usr/bin/dotnet', '/x/Murmli.Backend.Api.Tests.dll'],
    ]) {
      test('${commandLine.join(' ')} is a test host', () {
        expect(isTestHost(commandLine), isTrue);
      });
    }

    for (final commandLine in [
      ['dotnet', 'test', '--project', 'Murmli.Backend.Api.Tests'],
      ['/x/Murmli.Backend.Worker'],
      ['dotnet', '/x/Murmli.Backend.Api.dll'],
      <String>[],
    ]) {
      test('"${commandLine.join(' ')}" is no test host', () {
        expect(isTestHost(commandLine), isFalse);
      });
    }
  });

  group('isMarked', () {
    const launcher = (pid: 11, startedAt: '100', mark: 'boot');

    test('the whole entry among others is the marker', () {
      expect(
        isMarked(['HOME=/x', 'SYNC_SIMULATION_RUN=11-100-boot', ''], launcher),
        isTrue,
      );
    });

    for (final (description, entry) in [
      ('a longer value', 'SYNC_SIMULATION_RUN=11-100-boot2'),
      ('a longer name', 'MY_SYNC_SIMULATION_RUN=11-100-boot'),
      ('the marker inside another value', 'X=SYNC_SIMULATION_RUN=11-100-boot'),
      ('the marker of another launcher', 'SYNC_SIMULATION_RUN=11-101-boot'),
    ]) {
      test('$description does not match', () {
        expect(isMarked([entry], launcher), isFalse);
      });
    }
  });

  group('selectStartedChildren', () {
    final stateWritten = DateTime.utc(2026, 12, 23, 12);
    String startedAfter(Duration duration) =>
        '${fileTime(stateWritten.add(duration))}';
    final launcher = (
      pid: 11,
      startedAt: startedAfter(const Duration(minutes: -1)),
      mark: 'dartvm',
    );
    ProcessEntry child(int processId, String mark, Duration after) => (
      identity: (pid: processId, startedAt: startedAfter(after), mark: mark),
      parentPid: launcher.pid,
    );
    final dotnet = child(12, 'dotnet', Duration.zero);
    final commandShell = child(13, 'cmd', Duration.zero);

    Set<int> selected(ProcessRole role, List<ProcessEntry> table) => {
      for (final identity in selectStartedChildren(
        role,
        launcher: launcher,
        table: table,
        stateWritten: stateWritten,
      ))
        identity.pid,
    };

    for (final (role, expected) in [
      (ProcessRole.build, 12),
      (ProcessRole.environment, 12),
      (ProcessRole.flutter, 13),
    ]) {
      test('the ${role.name} process is the child $expected', () {
        expect(selected(role, [dotnet, commandShell]), {expected});
      });
    }

    for (final (description, entry) in [
      (
        'a child older than the launcher',
        child(12, 'dotnet', const Duration(minutes: -2)),
      ),
      ('a child with another name', child(12, 'powershell', Duration.zero)),
      (
        'a child started long after the state was written',
        child(12, 'dotnet', const Duration(seconds: 31)),
      ),
    ]) {
      test('$description is not selected', () {
        expect(selected(ProcessRole.environment, [entry]), isEmpty);
      });
    }

    test('a child started shortly after the state was written is selected', () {
      final entry = child(12, 'dotnet', const Duration(seconds: 30));

      expect(selected(ProcessRole.environment, [entry]), {12});
    });

    test('the limit holds when the launcher id has a new holder', () {
      final holder = (
        identity: (
          pid: launcher.pid,
          startedAt: startedAfter(const Duration(hours: 1)),
          mark: 'code',
        ),
        parentPid: 1,
      );
      final late = child(12, 'dotnet', const Duration(minutes: 5));

      expect(selected(ProcessRole.environment, [holder, late]), isEmpty);
    });

    test('two fitting children are both selected', () {
      final other = child(14, 'dotnet', const Duration(seconds: 1));

      expect(selected(ProcessRole.environment, [dotnet, other]), {12, 14});
    });
  });

  group('fileTime', () {
    test('counts 100 ns from 1601', () {
      expect(fileTime(DateTime.utc(1970)), 116444736000000000);
      expect(
        fileTime(DateTime.utc(2026, 1, 1, 0, 0, 0, 0, 1)),
        134116992000000010,
      );
    });

    test('is the same for local time', () {
      final time = DateTime.utc(2026, 7, 1, 12);

      expect(fileTime(time.toLocal()), fileTime(time));
    });
  });

  group('selectProcessTree', () {
    ProcessIdentity identity(int processId, int startedAt) =>
        (pid: processId, startedAt: '$startedAt', mark: 'process');
    ProcessEntry entry(int processId, int parentPid, int startedAt) =>
        (identity: identity(processId, startedAt), parentPid: parentPid);
    final root = identity(10, 100);

    test('a deep tree is selected with parents first', () {
      final selected = selectProcessTree(
        [root],
        [
          entry(13, 12, 130),
          entry(12, 11, 120),
          entry(11, 10, 110),
          entry(10, 1, 100),
          entry(14, 1, 140),
        ],
      );

      expect(selected.map((process) => process.pid), [10, 11, 12, 13]);
    });

    test('a child older than a reused parent id is left alone', () {
      final selected = selectProcessTree(
        [root],
        [entry(10, 1, 100), entry(11, 10, 50)],
      );

      expect(selected, [root]);
    });

    test('a child of the new holder of the parent id is left alone', () {
      final selected = selectProcessTree(
        [root],
        [entry(10, 1, 200), entry(11, 10, 150), entry(12, 10, 210)],
        endTimes: {root: 300},
      );

      expect(selected.map((process) => process.pid), [11]);
    });

    test('an ended root gives the children started until its end', () {
      final selected = selectProcessTree(
        [root],
        [entry(11, 10, 110), entry(12, 11, 120), entry(13, 10, 151)],
        endTimes: {root: 150},
      );

      expect(selected.map((process) => process.pid), [11, 12]);
    });

    test('an ended root without a known end gives nothing', () {
      final selected = selectProcessTree([root], [entry(11, 10, 110)]);

      expect(selected, isEmpty);
    });

    test('a child started below a killed member is found', () {
      final selected = selectProcessTree(
        [root, identity(11, 110)],
        [entry(12, 11, 120), entry(13, 11, 140)],
        endTimes: {identity(11, 110): 130},
      );

      expect(selected.map((process) => process.pid), [12]);
    });

    test('a shell that a later, ended holder of a recorded id started is left '
        'alone', () {
      // After a reboot the id of the recorded process went to a program that
      // started the shell of the user and ended.
      final table = [entry(20, 10, 900000), entry(21, 20, 900100)];

      expect(selectProcessTree([root], table), isEmpty);
      expect(selectPossibleChildren(root, table), [identity(20, 900000)]);
    });

    test('a test host is looked for only shortly after its environment', () {
      final environment = identity(10, 100);
      final latest = 100 + const Duration(minutes: 6).inMicroseconds * 10;

      expect(latestTestHostStart(environment), latest);
      expect(
        selectChildren(environment, [
          entry(11, 10, latest),
          entry(12, 10, latest + 1),
        ], endedAt: latestTestHostStart(environment)),
        [identity(11, latest)],
      );
    });

    test('a new holder of a recorded id with another mark is left alone', () {
      final selected = selectProcessTree(
        [root],
        [
          (
            identity: (pid: root.pid, startedAt: root.startedAt, mark: 'code'),
            parentPid: 1,
          ),
        ],
      );

      expect(selected, isEmpty);
    });

    test('a Linux process is found after its name changed, not after a '
        'reboot', () {
      ProcessIdentity running(String name, {required String bootId}) =>
          linuxIdentity(
            12,
            readProcStat(
              '12 ($name) S 1 12 12 0 -1 4194304 1 0 0 0 0 0 0 0 20 0 1 0 '
              '987654 1000 100',
            ),
            bootId: bootId,
          );
      final recordedAsShell = running('bash', bootId: 'first');

      expect(
        selectProcessTree(
          [recordedAsShell],
          [(identity: running('dart', bootId: 'first'), parentPid: 1)],
        ),
        [recordedAsShell],
      );
      expect(
        selectProcessTree(
          [recordedAsShell],
          [(identity: running('bash', bootId: 'second'), parentPid: 1)],
        ),
        isEmpty,
      );
    });

    test('a spared process and what it started are left alone', () {
      final selected = selectProcessTree(
        [root],
        [entry(10, 1, 100), entry(11, 10, 110), entry(12, 11, 120)],
        spared: {11},
      );

      expect(selected, [root]);
    });

    test('the ancestry ends before a later holder of a parent id', () {
      final ancestry = selectAncestry(13, [
        entry(13, 12, 130),
        entry(12, 11, 120),
        entry(11, 10, 200),
      ]);

      expect(ancestry, {13, 12});
    });
  });

  group('endProcessTree', () {
    Future<void> killRunning(Set<ProcessIdentity> processes) async {
      final running = await readProcessIdentities([
        for (final process in processes) process.pid,
      ]);
      for (final process in running.intersection(processes)) {
        Process.killPid(process.pid, ProcessSignal.sigkill);
      }
    }

    test(
      'a child of an ended command shell is ended only with its observed '
      'end',
      () async {
        final shell = await Process.start('cmd.exe', [
          '/c',
          'start /b ping -n 60 127.0.0.1 >nul & ping -n 15 127.0.0.1 >nul',
        ]);
        final root = (await readProcessIdentities([shell.pid])).single;
        var children = <ProcessIdentity>{};
        addTearDown(() => killRunning(children));
        while (children.where((child) => child.mark == 'PING').length < 2) {
          children = await readChildren(root);
        }
        await shell.stdout.drain<void>().timeout(
          const Duration(seconds: 1),
          onTimeout: () {},
        );
        await shell.exitCode;
        final endedAt = fileTime(DateTime.now());
        final ids = [for (final child in children) child.pid];

        await endProcessTree(root);
        final spared = await readProcessIdentities(ids);
        await endProcessTree(root, rootEndedAt: () => endedAt);

        expect(spared, isNotEmpty);
        expect(await readProcessIdentities(ids), isEmpty);
      },
      testOn: 'windows',
      timeout: const Timeout(Duration(minutes: 1)),
    );

    test('a shell is ended with its child and nothing else', () async {
      // Waiting keeps the shell from replacing itself with its child.
      final shell = await Process.start('sh', ['-c', 'sleep 60 & wait']);
      addTearDown(() => shell.kill(ProcessSignal.sigkill));
      final unrelated = await Process.start('sleep', ['60']);
      addTearDown(() => unrelated.kill(ProcessSignal.sigkill));
      final root = (await readProcessIdentities([shell.pid])).single;
      var children = <ProcessIdentity>{};
      addTearDown(() => killRunning(children));
      while (children.isEmpty) {
        children = await readChildren(root);
      }

      await endProcessTree(root);

      final running = await readProcessIdentities([
        shell.pid,
        for (final child in children) child.pid,
        unrelated.pid,
      ]);
      expect(running.map((identity) => identity.pid), [unrelated.pid]);
    }, testOn: 'mac-os || linux');
  });

  group('readProcessIdentities', () {
    test('the running process keeps its identity', () async {
      final first = await readProcessIdentities([pid]);
      final second = await readProcessIdentities([pid]);

      expect(first.single.pid, pid);
      expect(second, first);
    });

    test('an id that does not exist gives nothing', () async {
      expect(await readProcessIdentities([999999999]), isEmpty);
    });
  });
}
