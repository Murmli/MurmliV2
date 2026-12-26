import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'environment.dart';
import 'run_state.dart';

const _commandLimit = Duration(seconds: 15);
const _outputLimit = Duration(seconds: 10);
const _testHostName = 'Murmli.Backend.Api.Tests';
const _runMarkerVariable = 'SYNC_SIMULATION_RUN';
const _maxEndingRounds = 5;
const _endingPause = Duration(milliseconds: 200);
// How long after its last write a state file can still precede the start of
// the process it names as starting.
const _startingReserve = Duration(seconds: 30);
const _testHostReserve = Duration(minutes: 1);
// From 1601, where Windows file times begin, to 1970.
const _fileTimeEpoch = Duration(days: 134774);

final _psRow = RegExp(r'^ *(\d+) +(\d+) (.{24}) +(.*)$');

// Windows lists a process with its parent only through CIM, but the recorded
// start time comes from Get-Process, which is more precise.
const _tableQuery =
    r'$running = @{}; Get-Process | ForEach-Object { $running[$_.Id] = $_ }; '
    r'Get-CimInstance Win32_Process | ForEach-Object { '
    r'$process = $running[[int]$_.ProcessId]; '
    r'if ($process -and $_.CreationDate) { '
    r'$created = $_.CreationDate.ToFileTimeUtc(); '
    r'$started = if ($process.StartTime) '
    r'{ $process.StartTime.ToFileTimeUtc() } else { $created }; '
    // A larger gap means another process got the id between the two queries.
    r'if ([math]::Abs($started - $created) -lt 10000) { '
    r"'{0} {1} {2} {3}' -f $_.ProcessId, $_.ParentProcessId, $started, "
    r'$process.ProcessName } } }';

/// The mark tells apart the holders of one id: the process name on Windows and
/// the boot on Linux and macOS, where a process changes its name when it
/// replaces its program. Linux also counts its start from the boot.
typedef ProcessIdentity = ({int pid, String startedAt, String mark});

typedef ProcessEntry = ({ProcessIdentity identity, int parentPid});

typedef ProcStat = ({int parentPid, String startedAt});

typedef PsRow = ({int pid, int parentPid, String startedAt, String program});

/// [time] as Windows counts the start of a process, in 100 ns since 1601.
int fileTime(DateTime time) =>
    (time.microsecondsSinceEpoch + _fileTimeEpoch.inMicroseconds) * 10;

/// A started process whose output is passed to `onLine` from the start.
class ChildProcess {
  ChildProcess._(this._process, void Function(String line) onLine) {
    if (Platform.isWindows) {
      unawaited(
        _process.exitCode.then((_) => _endedAt = fileTime(DateTime.now())),
      );
    }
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
  int? _endedAt;

  /// The [fileTime] at which the end was observed. Null before that and
  /// on Linux and macOS.
  int? get endedAt => _endedAt;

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
Future<String> readOutput(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
}) async {
  final process = await Process.start(
    executable,
    arguments,
    environment: environment,
  );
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
          (pid: int.parse(match[1]!), startedAt: match[2]!, mark: match[3]!),
    };
  } else if (Platform.isLinux) {
    found = {
      for (final processId in queried)
        if (_readStatOf(processId) case final stat?)
          linuxIdentity(processId, stat, bootId: _bootId),
    };
  } else if (Platform.isMacOS) {
    // `ps -p` fails as a whole when one of the ids does not exist.
    found = {
      for (final (:identity, parentPid: _) in await _readPsTable())
        if (queried.contains(identity.pid)) identity,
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

ProcessIdentity linuxIdentity(
  int processId,
  ProcStat stat, {
  required String bootId,
}) => (pid: processId, startedAt: stat.startedAt, mark: bootId);

ProcStat readProcStat(String line) {
  final fields = line.substring(line.lastIndexOf(')') + 2).split(' ');
  return (parentPid: int.parse(fields[1]), startedAt: fields[19]);
}

/// The start time is in seconds since 1970.
PsRow readPsRow(String line) {
  final match = _psRow.firstMatch(line)!;
  final startedAt = HttpDate.parse(match[3]!).millisecondsSinceEpoch;
  return (
    pid: int.parse(match[1]!),
    parentPid: int.parse(match[2]!),
    startedAt: '${startedAt ~/ Duration.millisecondsPerSecond}',
    program: match[4]!,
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

/// The variable that everything started by the run of [launcher] inherits.
Map<String, String> runMarker(ProcessIdentity launcher) => {
  _runMarkerVariable: _runMarkerValue(launcher),
};

bool isMarked(List<String> environment, ProcessIdentity launcher) =>
    environment.contains('$_runMarkerVariable=${_runMarkerValue(launcher)}');

String _runMarkerValue(ProcessIdentity launcher) =>
    '${launcher.pid}-${launcher.startedAt}-${launcher.mark}';

/// The running processes that carry the marker of the run of [launcher]. None
/// on Windows. macOS hides the environment of some programs, for example
/// `dotnet`.
Future<Set<ProcessIdentity>> readMarkedProcesses(
  ProcessIdentity launcher,
) async {
  if (Platform.isWindows) {
    return const {};
  }
  // Read before the environments: a foreign process that gets the id of a
  // marked one in between is then not taken for it.
  final table = await readProcessTable();
  final environments = Platform.isMacOS
      ? await _readPsEnvironments()
      : {
          for (final (:identity, parentPid: _) in table)
            identity.pid: _readProcList(identity.pid, 'environ'),
        };
  return {
    for (final (:identity, parentPid: _) in table)
      if (int.parse(identity.startedAt) >= int.parse(launcher.startedAt) &&
          isMarked(environments[identity.pid] ?? const [], launcher))
        identity,
  };
}

Future<List<ProcessEntry>> readProcessTable() async {
  final List<ProcessEntry> table;
  if (Platform.isWindows) {
    final answer = await _queryPowerShell(_tableQuery);
    final entry = RegExp(r'^(\d+) (\d+) (\d+) (.+)$');
    table = [
      for (final line in const LineSplitter().convert(answer))
        if (entry.firstMatch(line) case final match?)
          (
            identity: (
              pid: int.parse(match[1]!),
              startedAt: match[3]!,
              mark: match[4]!,
            ),
            parentPid: int.parse(match[2]!),
          ),
    ];
  } else if (Platform.isLinux) {
    table = [
      for (final MapEntry(key: processId, value: stat)
          in _readProcTable().entries)
        (
          identity: linuxIdentity(processId, stat, bootId: _bootId),
          parentPid: stat.parentPid,
        ),
    ];
  } else if (Platform.isMacOS) {
    table = await _readPsTable();
  } else {
    throw _unsupportedSystem();
  }
  if (!table.any((entry) => entry.identity.pid == pid)) {
    throw StateError('The process query did not list its own caller.');
  }
  return table;
}

/// The processes of [table] that name [parent] as their parent and fit by start
/// time. Below an ended parent they may belong to a foreign process that got
/// its id and has ended too.
List<ProcessIdentity> selectPossibleChildren(
  ProcessIdentity parent,
  List<ProcessEntry> table,
) {
  // Whoever holds the id by now has children of its own, all started after it.
  final holder = table
      .where((entry) => entry.identity.pid == parent.pid)
      .firstOrNull
      ?.identity;
  final takenOverAt = holder == null || holder == parent
      ? null
      : int.parse(holder.startedAt);
  return [
    for (final (:identity, :parentPid) in table)
      if (parentPid == parent.pid &&
          identity.pid != parent.pid &&
          int.parse(identity.startedAt) >= int.parse(parent.startedAt) &&
          (takenOverAt == null || int.parse(identity.startedAt) < takenOverAt))
        identity,
  ];
}

/// The processes of [table] that [parent] started itself. Once it has ended,
/// those are only the ones started until [endedAt], the latest time it is known
/// to have run; without it none. Linux and macOS give the children of an ended
/// process another parent.
List<ProcessIdentity> selectChildren(
  ProcessIdentity parent,
  List<ProcessEntry> table, {
  int? endedAt,
}) {
  final possible = selectPossibleChildren(parent, table);
  if (table.any((entry) => entry.identity == parent)) {
    return possible;
  }
  return [
    for (final child in possible)
      if (endedAt != null && int.parse(child.startedAt) <= endedAt) child,
  ];
}

/// Those of [known] that run and everything started below any of them, parents
/// first. A [spared] id is neither selected nor searched. [endTimes] holds what
/// [selectChildren] needs for those that have ended.
List<ProcessIdentity> selectProcessTree(
  Iterable<ProcessIdentity> known,
  List<ProcessEntry> table, {
  Set<int> spared = const {},
  Map<ProcessIdentity, int> endTimes = const {},
}) {
  final found = [
    for (final identity in known)
      if (!spared.contains(identity.pid)) identity,
  ];
  final seen = {...found};
  for (var index = 0; index < found.length; index++) {
    final parent = found[index];
    for (final child in selectChildren(
      parent,
      table,
      endedAt: endTimes[parent],
    )) {
      if (!spared.contains(child.pid) && seen.add(child)) {
        found.add(child);
      }
    }
  }
  final running = {for (final entry in table) entry.identity};
  return [...found.where(running.contains)];
}

Set<int> selectAncestry(int processId, List<ProcessEntry> table) {
  final entries = {for (final entry in table) entry.identity.pid: entry};
  final ancestry = {processId};
  var child = entries[processId];
  while (child != null) {
    final parent = entries[child.parentPid];
    // A later holder of the parent id is no ancestor.
    if (parent == null ||
        int.parse(parent.identity.startedAt) >
            int.parse(child.identity.startedAt) ||
        !ancestry.add(parent.identity.pid)) {
      break;
    }
    child = parent;
  }
  return ancestry;
}

Future<Set<ProcessIdentity>> readChildren(
  ProcessIdentity parent, {
  int? endedAt,
}) async => {
  ...selectChildren(parent, await readProcessTable(), endedAt: endedAt),
};

/// The processes a launcher that is gone may have been about to record for
/// [role], when it last wrote its state at [stateWritten]. Needs the process
/// name as the mark, so it works on Windows only.
Set<ProcessIdentity> selectStartedChildren(
  ProcessRole role, {
  required ProcessIdentity launcher,
  required List<ProcessEntry> table,
  required DateTime stateWritten,
}) {
  final name = switch (role) {
    ProcessRole.build || ProcessRole.environment => 'dotnet',
    // `flutter.bat` runs in a command shell.
    ProcessRole.flutter => 'cmd',
    ProcessRole.testHost => null,
  };
  return {
    for (final child in selectChildren(
      launcher,
      table,
      endedAt: fileTime(stateWritten.add(_startingReserve)),
    ))
      if (child.mark == name) child,
  };
}

/// The latest start of the test host of [environment], a `dotnet test` of an
/// earlier run whose end nobody observed. Windows only.
int latestTestHostStart(ProcessIdentity environment) =>
    int.parse(environment.startedAt) +
    (environmentStartDeadline + _testHostReserve).inMicroseconds * 10;

Future<ProcessIdentity?> findTestHost(
  ProcessIdentity environment, {
  int? endedAt,
}) async {
  for (final child in await readChildren(environment, endedAt: endedAt)) {
    if (Platform.isWindows
        ? child.mark == _testHostName
        : isTestHost(await _readCommandLine(child.pid))) {
      return child;
    }
  }
  return null;
}

/// Kills [root] and everything started below it, and looks again for what was
/// started meanwhile. Below an ended [root] it needs [rootEndedAt], the
/// observed end. Never kills the caller or its ancestors. Throws a
/// [StateError] when something stays.
Future<void> endProcessTree(
  ProcessIdentity root, {
  int? Function()? rootEndedAt,
}) async {
  final known = {root};
  final endTimes = <ProcessIdentity, int>{};
  for (var round = 0; round < _maxEndingRounds; round++) {
    final table = await readProcessTable();
    // Asked after the query, during which an end that was due arrives.
    if (rootEndedAt?.call() case final endedAt?) {
      endTimes.putIfAbsent(root, () => endedAt);
    }
    final found = selectProcessTree(
      known,
      table,
      spared: selectAncestry(pid, table),
      endTimes: endTimes,
    );
    if (found.isEmpty) {
      return;
    }
    for (final identity in found) {
      if (Process.killPid(identity.pid, ProcessSignal.sigkill) &&
          Platform.isWindows) {
        endTimes.putIfAbsent(identity, () => fileTime(DateTime.now()));
      }
      known.add(identity);
    }
    await Future<void>.delayed(_endingPause);
  }
  throw StateError('The processes of ${root.pid} did not end.');
}

UnsupportedError _unsupportedSystem() => UnsupportedError(
  'Processes can only be identified on Windows, Linux and macOS.',
);

/// The exit code says nothing when an id does not exist, so callers check that
/// the answer lists their own process.
Future<String> _queryPowerShell(String command) => readOutput(
  'powershell.exe',
  ['-NoProfile', '-NonInteractive', '-Command', '$command; exit 0'],
);

final _bootId = File('/proc/sys/kernel/random/boot_id')
    .readAsStringSync()
    .trim();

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

final Future<String> _bootSessionId = readOutput('sysctl', [
  '-n',
  'kern.bootsessionuuid',
]).then((output) => output.trim());

Future<List<PsRow>> _readPsRows() async {
  final output = await readOutput(
    'ps',
    ['-axo', 'pid=,ppid=,lstart=,comm='],
    environment: {'LC_ALL': 'C', 'TZ': 'UTC'},
  );
  return [...const LineSplitter().convert(output).map(readPsRow)];
}

Future<List<ProcessEntry>> _readPsTable() async {
  final bootSessionId = await _bootSessionId;
  return [
    for (final row in await _readPsRows())
      (
        identity: (pid: row.pid, startedAt: row.startedAt, mark: bootSessionId),
        parentPid: row.parentPid,
      ),
  ];
}

/// On macOS only the program.
Future<List<String>> _readCommandLine(int processId) async {
  if (Platform.isMacOS) {
    return [
      for (final row in await _readPsRows())
        if (row.pid == processId) row.program,
    ];
  }
  return _readProcList(processId, 'cmdline');
}

/// The command line of each process followed by its environment, split at
/// whitespace. It holds secrets of other programs, so it must never reach a log
/// or an error.
Future<Map<int, List<String>>> _readPsEnvironments() async {
  final output = await readOutput(
    'ps',
    ['-axwwE', '-o', 'pid=,command='],
    environment: {'LC_ALL': 'C'},
  );
  final environments = {
    for (final line in const LineSplitter().convert(output))
      if (line.trim().split(RegExp(r'\s+')) case [final id, ...final words])
        ?int.tryParse(id): words,
  };
  if (!environments.containsKey(pid)) {
    throw StateError('The environment query did not list its own caller.');
  }
  return environments;
}

List<String> _readProcList(int processId, String name) {
  try {
    return File('/proc/$processId/$name')
        .readAsStringSync(encoding: latin1)
        .split('\u0000');
  } on FileSystemException {
    return const [];
  }
}
