import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/processes.dart';
import '../../../tool/sync_simulation/run_state.dart';

void main() {
  group('readProcStat', () {
    test('a name with a space and a closing bracket is read whole', () {
      final stat = readProcStat(
        '4711 (tmux: a) b) S 42 4711 4711 0 -1 4194304 1 0 0 0 0 0 0 0 20 0 '
        '1 0 987654 1000 100',
      );

      expect(stat.name, 'tmux: a) b');
      expect(stat.parentPid, 42);
      expect(stat.startedAt, '987654');
    });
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

  group('selectStartedChildren', () {
    const launcher = (pid: 11, startedAt: '100', mark: 'dartvm');
    const dotnet = (pid: 12, startedAt: '200', mark: 'dotnet');
    const commandShell = (pid: 13, startedAt: '200', mark: 'cmd');
    const otherDotnet = (pid: 14, startedAt: '300', mark: 'dotnet');

    for (final (role, expected) in [
      (ProcessRole.build, dotnet),
      (ProcessRole.environment, dotnet),
      (ProcessRole.flutter, commandShell),
    ]) {
      test('the ${role.name} process is the ${expected.mark} child', () {
        final children = selectStartedChildren(
          role,
          launcher: launcher,
          children: {dotnet, commandShell},
        );

        expect(children, {expected});
      });
    }

    for (final (description, children) in [
      (
        'a child older than the launcher',
        {(pid: 12, startedAt: '99', mark: 'dotnet')},
      ),
      (
        'a child with another name',
        {(pid: 12, startedAt: '200', mark: 'powershell')},
      ),
    ]) {
      test('$description is not selected', () {
        final selected = selectStartedChildren(
          ProcessRole.environment,
          launcher: launcher,
          children: children,
        );

        expect(selected, isEmpty);
      });
    }

    test('two fitting children are both selected', () {
      final selected = selectStartedChildren(
        ProcessRole.environment,
        launcher: launcher,
        children: {dotnet, otherDotnet},
      );

      expect(selected, {dotnet, otherDotnet});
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
      );

      expect(selected.map((process) => process.pid), [11]);
    });

    test('an ended root gives its running children', () {
      final selected = selectProcessTree(
        [root],
        [entry(11, 10, 110), entry(12, 11, 120)],
      );

      expect(selected.map((process) => process.pid), [11, 12]);
    });

    test('a child started below an ended member is found', () {
      final selected = selectProcessTree(
        [root, identity(11, 110)],
        [entry(12, 11, 120)],
      );

      expect(selected.map((process) => process.pid), [12]);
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
    test('a child of an ended command shell is ended', () async {
      final shell = await Process.start('cmd.exe', [
        '/c',
        'start /b ping -n 60 127.0.0.1 >nul & ping -n 4 127.0.0.1 >nul',
      ]);
      final root = (await readProcessIdentities([shell.pid])).single;
      var children = <ProcessIdentity>{};
      while (children.where((child) => child.mark == 'PING').length < 2) {
        children = await readChildren(root);
      }
      await shell.stdout.drain<void>().timeout(
        const Duration(seconds: 1),
        onTimeout: () {},
      );
      await shell.exitCode;

      await endProcessTree(root);

      expect(
        await readProcessIdentities([for (final child in children) child.pid]),
        isEmpty,
      );
    }, testOn: 'windows');
  });

  group('readProcessIdentities', () {
    test('the running process keeps its identity', () async {
      final first = await readProcessIdentities([pid]);
      final second = await readProcessIdentities([pid]);

      expect(first.single.pid, pid);
      expect(second, first);
    }, testOn: 'windows || linux');

    test('an id that does not exist gives nothing', () async {
      expect(await readProcessIdentities([999999999]), isEmpty);
    }, testOn: 'windows || linux');
  });
}
