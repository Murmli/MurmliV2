import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/processes.dart';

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
