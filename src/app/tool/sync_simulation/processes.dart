import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'run_state.dart';

const _commandLimit = Duration(seconds: 15);
const _outputLimit = Duration(seconds: 10);
const _testHostName = 'Murmli.Backend.Api.Tests';

typedef ProcessIdentity = ({int pid, String startedAt, String name});

typedef ProcStat = ({String name, int parentPid, String startedAt});

/// A started process whose output is passed to `onLine` from the start.
class ChildProcess {
  ChildProcess._(this._process, void Function(String line) onLine) {
    _outputClosed = [
      for (final output in [_process.stdout, _process.stderr])
        output
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .forEach((line) {
              onLine(line);
            }),
    ].wait.then((_) {});
  }

  static Future<ChildProcess> start(
    String executable,
    List<String> arguments, {
    required void Function(String line) onLine,
    String? workingDirectory,
    Map<String, String>? environment,
  }) async {
    final process = await Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: environment,
    );
    // A closed input keeps a batch prompt from waiting for an answer.
    unawaited(process.stdin.close());
    return ChildProcess._(process, onLine);
  }

  final Process _process;
  late final Future<void> _outputClosed;

  int get processId => _process.pid;

  Future<int> get exitCode => _process.exitCode;

  void kill() => _process.kill();

  /// False when the output did not close in time, because a surviving child of
  /// the process keeps the pipes open.
  Future<bool> drain() => _outputClosed
      .then((_) => true)
      .timeout(_outputLimit, onTimeout: () => false);
}

/// The standard output of a short command. Throws a [ProcessException] when
/// the command fails and a [TimeoutException] when it takes too long.
Future<String> readOutput(String executable, List<String> arguments) async {
  final process = await Process.start(executable, arguments);
  unawaited(process.stdin.close());
  try {
    final (output, errors, code) = await (
      process.stdout.transform(systemEncoding.decoder).join(),
      process.stderr.transform(systemEncoding.decoder).join(),
      process.exitCode,
    ).wait.timeout(_commandLimit);
    if (code != 0) {
      throw ProcessException(executable, arguments, errors, code);
    }
    return output;
  } on TimeoutException {
    process.kill();
    rethrow;
  }
}

/// The identities of those [processIds] that belong to a running process.
Future<Set<ProcessIdentity>> readProcessIdentities(
  Iterable<int> processIds,
) async {
  final requested = {...processIds};
  final queried = {...requested, pid};
  final Set<ProcessIdentity> found;
  if (Platform.isWindows) {
    final answer = await _queryPowerShell(
      'Get-Process -Id ${queried.join(',')} -ErrorAction SilentlyContinue | '
      r"ForEach-Object { '{0} {1} {2}' -f $_.Id, $_.StartTime.ToFileTimeUtc(), "
      r'$_.ProcessName }',
    );
    final identity = RegExp(r'^(\d+) (\d+) (.+)$');
    found = {
      for (final line in const LineSplitter().convert(answer))
        if (identity.firstMatch(line) case final match?)
          (pid: int.parse(match[1]!), startedAt: match[2]!, name: match[3]!),
    };
  } else if (Platform.isLinux) {
    found = {
      for (final processId in queried)
        if (_readStatOf(processId) case final stat?)
          (pid: processId, startedAt: stat.startedAt, name: stat.name),
    };
  } else {
    throw _unsupportedSystem();
  }
  // Without this a failed query would look like "nothing is alive".
  if (!found.any((identity) => identity.pid == pid)) {
    throw StateError('The process query did not list its own caller.');
  }
  return {
    for (final identity in found)
      if (requested.contains(identity.pid)) identity,
  };
}

ProcStat readProcStat(String line) {
  final nameEnd = line.lastIndexOf(')');
  final fields = line.substring(nameEnd + 2).split(' ');
  return (
    name: line.substring(line.indexOf('(') + 1, nameEnd),
    parentPid: int.parse(fields[1]),
    startedAt: fields[19],
  );
}

bool isTestHost(List<String> commandLine) {
  String fileName(String path) => path.split(RegExp(r'[/\\]')).last;
  return switch (commandLine) {
    [final program, ...] when fileName(program) == _testHostName => true,
    [final program, final library, ...] =>
      fileName(program) == 'dotnet' &&
          fileName(library) == '$_testHostName.dll',
    _ => false,
  };
}

/// The running processes that [parent] started. It may have ended on Windows
/// but not on Linux, where its children get another parent.
Future<Set<ProcessIdentity>> readChildren(ProcessIdentity parent) async {
  final Set<ProcessIdentity> children;
  if (Platform.isWindows) {
    children = await readProcessIdentities(await _readChildIds(parent.pid));
  } else if (Platform.isLinux) {
    children = {
      for (final MapEntry(key: processId, value: stat)
          in _readProcTable().entries)
        if (stat.parentPid == parent.pid)
          (pid: processId, startedAt: stat.startedAt, name: stat.name),
    };
  } else {
    throw _unsupportedSystem();
  }
  // Whoever holds the id by now has children of its own, all started after it.
  final holder = (await readProcessIdentities([parent.pid])).firstOrNull;
  final takenOverAt = holder == null || holder == parent
      ? null
      : int.parse(holder.startedAt);
  return {
    for (final child in children)
      if (int.parse(child.startedAt) >= int.parse(parent.startedAt) &&
          (takenOverAt == null || int.parse(child.startedAt) < takenOverAt))
        child,
  };
}

/// The process a launcher was about to record for [role], or null unless
/// exactly one of its [children] fits.
ProcessIdentity? selectStartedChild(
  ProcessRole role, {
  required ProcessIdentity launcher,
  required Set<ProcessIdentity> children,
}) {
  final name = switch (role) {
    ProcessRole.build || ProcessRole.environment => 'dotnet',
    // `flutter.bat` runs in a command shell.
    ProcessRole.flutter => 'cmd',
    ProcessRole.testHost => null,
  };
  return children
      .where(
        (child) =>
            child.name == name &&
            int.parse(child.startedAt) >= int.parse(launcher.startedAt),
      )
      .singleOrNull;
}

/// The test host of the `dotnet test` process [environment].
Future<ProcessIdentity?> findTestHost(ProcessIdentity environment) async {
  for (final child in await readChildren(environment)) {
    if (Platform.isWindows
        ? child.name == _testHostName
        : isTestHost(_readCommandLine(child.pid))) {
      return child;
    }
  }
  return null;
}

/// Kills the process and everything it started.
Future<void> endProcessTree(int processId) async {
  if (Platform.isWindows) {
    await readOutput('taskkill', ['/F', '/T', '/PID', '$processId']);
    return;
  }
  if (!Platform.isLinux) {
    throw _unsupportedSystem();
  }
  final table = _readProcTable();
  void killWithDescendants(int parentId) {
    for (final MapEntry(key: childId, value: stat) in table.entries) {
      if (stat.parentPid == parentId) {
        killWithDescendants(childId);
      }
    }
    Process.killPid(parentId, ProcessSignal.sigkill);
  }

  killWithDescendants(processId);
}

UnsupportedError _unsupportedSystem() =>
    UnsupportedError('Processes can only be identified on Windows and Linux.');

/// The exit code says nothing when an id does not exist, so callers check that
/// the answer lists their own process.
Future<String> _queryPowerShell(String command) => readOutput(
  'powershell.exe',
  ['-NoProfile', '-NonInteractive', '-Command', '$command; exit 0'],
);

Future<List<int>> _readChildIds(int parentProcessId) async {
  final answer = await _queryPowerShell(
    "Get-CimInstance Win32_Process -Filter 'ParentProcessId=$parentProcessId "
    "OR ProcessId=$pid' | ForEach-Object "
    r"{ '{0} {1}' -f $_.ProcessId, $_.ParentProcessId }",
  );
  final processes = [
    for (final line in const LineSplitter().convert(answer))
      if (line.split(' ') case [final processId, final parentId])
        (processId: int.parse(processId), parentId: int.parse(parentId)),
  ];
  if (!processes.any((process) => process.processId == pid)) {
    throw StateError('The process query did not list its own caller.');
  }
  return [
    for (final process in processes)
      if (process.parentId == parentProcessId) process.processId,
  ];
}

ProcStat? _readStatOf(int processId) {
  try {
    return readProcStat(
      File('/proc/$processId/stat').readAsStringSync(encoding: latin1),
    );
  } on FileSystemException {
    return null;
  }
}

Map<int, ProcStat> _readProcTable() => {
  for (final processId
      in Directory('/proc')
          .listSync(followLinks: false)
          .map((entry) => int.tryParse(entry.path.split('/').last))
          .nonNulls)
    processId: ?_readStatOf(processId),
};

List<String> _readCommandLine(int processId) {
  try {
    return File('/proc/$processId/cmdline')
        .readAsStringSync(encoding: latin1)
        .split('\u0000');
  } on FileSystemException {
    return const [];
  }
}
