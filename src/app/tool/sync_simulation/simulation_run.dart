import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'environment.dart';
import 'output.dart';
import 'processes.dart';
import 'run_state.dart';

const _sessionLabel = 'org.testcontainers.session-id';
const _ryukLabel = 'org.testcontainers.ryuk=true';
const _childLimit = Duration(seconds: 10);
const _environmentLimit = Duration(seconds: 30);
// Longer than the 60 s after which a Ryuk without a client ends itself.
const _unrecordedContainerLimit = Duration(seconds: 90);

/// Owns everything one run of the command starts, so there is one way to stop
/// it.
class SimulationRun {
  SimulationRun._(this._file, this._state, this._log);

  static Future<SimulationRun> begin(
    RunStateFile file, {
    required void Function(String line) log,
  }) async {
    final state = RunState(
      launcher: (await readProcessIdentities([pid])).single,
    );
    file.write(state);
    return SimulationRun._(file, state, log);
  }

  final RunStateFile _file;
  final RunState _state;
  final void Function(String line) _log;
  final _children = <ProcessRole, ChildProcess>{};
  Future<ChildProcess>? _starting;
  Future<void>? _identifying;
  Future<bool>? _stopping;
  var _hasUnidentifiedProcess = false;
  var _stopped = false;

  Future<ChildProcess> start(
    ProcessRole role,
    String executable,
    List<String> arguments, {
    required String workingDirectory,
    required void Function(String line) onLine,
    Map<String, String>? environment,
  }) {
    if (_stopping != null) {
      throw StateError('The run is stopping.');
    }
    return _starting = _start(
      role,
      executable,
      arguments,
      workingDirectory: workingDirectory,
      onLine: onLine,
      environment: environment,
    );
  }

  Future<ChildProcess> _start(
    ProcessRole role,
    String executable,
    List<String> arguments, {
    required String workingDirectory,
    required void Function(String line) onLine,
    Map<String, String>? environment,
  }) async {
    if (role == ProcessRole.environment) {
      _state.containersBefore.addAll(await _containerIds());
    }
    _state.starting = role;
    _file.write(_state);
    final child = await ChildProcess.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: {...?environment, ...runMarker(_state.launcher)},
      onLine: role == ProcessRole.environment
          ? (line) {
              onLine(line);
              _recordContainer(line);
            }
          : onLine,
    );
    _children[role] = child;
    try {
      final identity = (await readProcessIdentities([child.processId]))
          .firstOrNull;
      if (identity == null) {
        throw StateError('The ${role.name} process could not be identified.');
      }
      _state.processes[role] = identity;
      _state.starting = null;
      _file.write(_state);
    } on Object {
      child.kill();
      final closed = await child.drain();
      // The test host of an unidentified `dotnet test` cannot be looked up.
      _hasUnidentifiedProcess |= role == ProcessRole.environment || !closed;
      rethrow;
    }
    return child;
  }

  void _recordContainer(String line) {
    final containerId = readContainerId(line);
    if (containerId == null ||
        _stopped ||
        _state.containerIds.contains(containerId)) {
      return;
    }
    _state.containerIds.add(containerId);
    try {
      _file.write(_state);
    } on FileSystemException catch (error) {
      _log('$error');
    }
    if (_stopping == null) {
      _identifying ??= _identifyEnvironment(containerId);
    }
  }

  Future<void> _identifyEnvironment(String containerId) async {
    try {
      await _starting;
      final testHost = await findTestHost(
        _state.processes[ProcessRole.environment]!,
        endedAt: _children[ProcessRole.environment]?.endedAt,
      );
      if (testHost != null) {
        _state.processes[ProcessRole.testHost] = testHost;
        _file.write(_state);
      }
    } on Object catch (error) {
      _log('$error');
    }
    try {
      final session = (await readOutput('docker', [
        'inspect',
        '--format',
        '{{ index .Config.Labels "$_sessionLabel" }}',
        containerId,
      ])).trim();
      if (isSessionId(session)) {
        _state.sessionId = session;
        _file.write(_state);
      }
    } on Object catch (error) {
      _log('$error');
    }
  }

  /// Fails when the stop would have to guess what belongs to the environment.
  Future<void> requireEnvironmentIdentified() async {
    await _identifying;
    if (!_state.processes.containsKey(ProcessRole.testHost)) {
      throw const EnvironmentStartException('The test host was not found.');
    }
    if (_state.sessionId == null) {
      throw const EnvironmentStartException(
        'The container session was not found.',
      );
    }
  }

  /// Runs once. True when nothing of the run is left.
  Future<bool> stop() => _stopping ??= _stop();

  Future<bool> _stop() async {
    try {
      await _starting;
    } on Object catch (error) {
      _log('$error');
    }
    await _identifying;
    return _stopped = await stopRecorded(
      _state,
      _file,
      log: _log,
      children: _children,
      unknown: [
        if (_hasUnidentifiedProcess)
          'A started process could not be identified.',
      ],
    );
  }
}

/// Ends what the runs in [directory] left whose launcher is gone. False when
/// something of them remains.
Future<bool> stopLeftovers(
  Directory directory, {
  required void Function(String line) log,
}) async {
  var stopped = true;
  var processCount = 0;
  var containerCount = 0;
  for (final file in RunStateFile.all(directory)) {
    final content = file.read();
    // Its command ended since the listing.
    if (content == null) {
      continue;
    }
    final state = RunState.parse(content.source);
    if (state == null) {
      stderr.writeln(
        'Leftovers of an earlier run could not be determined. Its damaged '
        'state file is now ${file.setAside()}',
      );
      continue;
    }
    final holder = await readProcessIdentities([state.launcher.pid]);
    if (holder.contains(state.launcher)) {
      continue;
    }
    final unknown = await _recordMissedProcesses(state, file, content.written);
    final processes = await _aliveProcesses(state);
    _reportPossibleProcesses(state, await readProcessTable(), own: processes);
    final containers = await _ownContainers(state);
    stopped &= await stopRecorded(
      state,
      file,
      log: log,
      unknown: unknown,
      endTimes: {
        if (state.processes[ProcessRole.environment] case final environment?
            when Platform.isWindows)
          environment: latestTestHostStart(environment),
      },
    );
    processCount += processes.difference(await _aliveProcesses(state)).length;
    containerCount += containers.difference(await _ownContainers(state)).length;
  }
  if (processCount > 0 || containerCount > 0) {
    stdout.writeln(
      'Leftovers: ended $processCount processes and $containerCount '
      'containers of an earlier run',
    );
  }
  return stopped;
}

/// A killed launcher may not have recorded the process it was starting, or the
/// test host yet. Returns what may run without being determined.
Future<List<String>> _recordMissedProcesses(
  RunState state,
  RunStateFile file,
  DateTime stateWritten,
) async {
  final unknown = <String>[];
  if (state.starting case final role?) {
    if (Platform.isWindows) {
      final candidates = selectStartedChildren(
        role,
        launcher: state.launcher,
        table: await readProcessTable(),
        stateWritten: stateWritten,
      );
      if (candidates.length == 1) {
        state
          ..processes[role] = candidates.single
          ..starting = null;
        file.write(state);
      } else if (candidates.isNotEmpty) {
        unknown.add(
          'Process left: ${role.name}, one of '
          '${candidates.map((candidate) => candidate.pid).join(', ')}',
        );
      }
    } else if ((await readMarkedProcesses(state.launcher)).isEmpty) {
      // The process got another parent, so nothing tells which one it is.
      stderr.writeln(
        'A ${role.name} process of an earlier run may remain (${file.path}).',
      );
    }
  }
  if (state.processes[ProcessRole.environment] case final environment?
      when !state.processes.containsKey(ProcessRole.testHost)) {
    final testHost = await findTestHost(
      environment,
      endedAt: Platform.isWindows ? latestTestHostStart(environment) : null,
    );
    if (testHost != null) {
      state.processes[ProcessRole.testHost] = testHost;
      file.write(state);
    }
  }
  return unknown;
}

/// Nobody observed when a process of an earlier run ended, so what names it as
/// parent may as well be foreign and is only named.
void _reportPossibleProcesses(
  RunState state,
  List<ProcessEntry> table, {
  required Set<ProcessIdentity> own,
}) {
  final running = {for (final entry in table) entry.identity};
  final possible = {
    for (final parent in state.processes.values)
      if (!running.contains(parent))
        for (final child in selectPossibleChildren(parent, table))
          if (!own.contains(child)) child.pid,
  };
  if (possible.isNotEmpty) {
    stderr.writeln(
      'Processes of an earlier run may remain: ${possible.join(', ')}',
    );
  }
}

Future<Set<ProcessIdentity>> _aliveProcesses(RunState state) async => {
  ...selectProcessTree([
    ...state.processes.values,
    ...await readMarkedProcesses(state.launcher),
  ], await readProcessTable()),
};

/// Ends what [state] records and deletes [file] once nothing of it is left.
/// [children] are the process objects of a live run. [endTimes] bounds what
/// counts as started by a process that has ended without being observed.
Future<bool> stopRecorded(
  RunState state,
  RunStateFile file, {
  required void Function(String line) log,
  Map<ProcessRole, ChildProcess> children = const {},
  List<String> unknown = const [],
  Map<ProcessIdentity, int> endTimes = const {},
}) => _RecordedStop(
  state,
  file,
  log,
  children,
  {...unknown},
  {...endTimes},
).run();

class _RecordedStop {
  _RecordedStop(
    this._state,
    this._file,
    this._log,
    this._children,
    this._left,
    this._endTimes,
  );

  final RunState _state;
  final RunStateFile _file;
  final void Function(String line) _log;
  final Map<ProcessRole, ChildProcess> _children;
  final Set<String> _left;
  final Map<ProcessIdentity, int> _endTimes;

  Future<bool> run() async {
    await _endTree(ProcessRole.flutter);
    await _endTree(ProcessRole.build);
    if (_mayHaveContainers) {
      final progress = ProgressLine('Environment: stopping', transient: true);
      try {
        await _endEnvironment(_state.processes[ProcessRole.environment]);
      } finally {
        progress.end();
      }
    }
    await _endMarkedProcesses();
    await _confirmEnded();
    if (_left.isEmpty) {
      await _attempt('The state file could not be deleted.', () async {
        _file.delete();
      });
    }
    if (_left.isEmpty) {
      return true;
    }
    stderr.writeln('Not everything of the run could be confirmed as stopped.');
    _left.forEach(stderr.writeln);
    stderr.writeln('State: ${_file.path}');
    return false;
  }

  bool get _mayHaveContainers =>
      _state.processes.containsKey(ProcessRole.environment) ||
      _state.starting == ProcessRole.environment ||
      _state.containerIds.isNotEmpty ||
      _state.sessionId != null;

  Future<void> _endTree(ProcessRole role) async {
    if (_state.processes[role] case final identity?) {
      await _attempt(
        'The ${role.name} process could not be ended.',
        () => endProcessTree(
          identity,
          rootEndedAt: () => _children[role]?.endedAt,
        ),
      );
    }
    await _awaitEnd(role);
  }

  Future<void> _awaitEnd(ProcessRole role) async {
    if (_children[role] case final child?) {
      await _attempt(
        'The ${role.name} process or its output did not end.',
        () async {
          await child.exitCode.timeout(_childLimit);
          if (!await child.drain()) {
            throw TimeoutException('The output stayed open.');
          }
        },
      );
    }
  }

  Future<void> _endEnvironment(ProcessIdentity? environment) async {
    if (environment != null) {
      await _endDotnetTest(environment);
    }
    await _awaitEnd(ProcessRole.environment);

    final testHost = _state.processes[ProcessRole.testHost];
    Future<bool> isTestHostGone() async =>
        testHost == null || !await _isAlive(testHost);
    Future<bool> isClean() async =>
        await isTestHostGone() && (await _ownContainers(_state)).isEmpty;

    if (!await _holdsTwice(isClean, _environmentLimit)) {
      if (testHost != null) {
        await _quietly(() => endProcessTree(testHost));
      }
      await _quietly(() async {
        final containers = await _ownContainers(_state);
        if (containers.isNotEmpty) {
          await readOutput('docker', ['rm', '-f', '-v', ...containers]);
        }
      });
      if (!await _holdsTwice(isClean, _environmentLimit)) {
        _left.add('The environment did not stop in time.');
      }
    }
    if (_state.sessionId == null) {
      await _attempt('The containers could not be determined.', () async {
        if (await isTestHostGone()) {
          await _awaitUnrecordedContainers();
        }
      });
    }
  }

  /// Ends only `dotnet test`: its test host then disposes the containers
  /// itself, which it cannot do when the whole process tree is killed.
  Future<void> _endDotnetTest(ProcessIdentity environment) async {
    if (!Platform.isWindows) {
      // Keeps it from starting a test host behind the lookup.
      await _quietly(() async {
        if (await _isAlive(environment)) {
          Process.killPid(environment.pid, ProcessSignal.sigstop);
        }
      });
    }
    await _recordTestHost(environment);
    await _attempt('The dotnet test process could not be ended.', () async {
      if (await _isAlive(environment) &&
          Process.killPid(environment.pid, ProcessSignal.sigkill) &&
          Platform.isWindows) {
        _endTimes[environment] = fileTime(DateTime.now());
      }
    });
    if (Platform.isWindows) {
      await _recordTestHost(environment);
    }
  }

  Future<void> _recordTestHost(ProcessIdentity environment) async {
    if (_state.processes.containsKey(ProcessRole.testHost)) {
      return;
    }
    await _attempt('The test host could not be looked up.', () async {
      final testHost = await findTestHost(
        environment,
        endedAt:
            _children[ProcessRole.environment]?.endedAt ??
            _endTimes[environment],
      );
      if (testHost != null) {
        _state.processes[ProcessRole.testHost] = testHost;
        _file.write(_state);
      }
    });
  }

  /// Without a session, a container of this run cannot be told from a foreign
  /// one until its Ryuk has ended, so nothing gets removed here.
  Future<void> _awaitUnrecordedContainers() async {
    if (await _holdsTwice(
      () async => (await _newSessionContainers()).isEmpty,
      _unrecordedContainerLimit,
    )) {
      return;
    }
    final sessionsWithRyuk = _lines(
      await readOutput('docker', [
        'ps',
        '--filter',
        'label=$_ryukLabel',
        '--format',
        '{{.Label "$_sessionLabel"}}',
      ]),
    ).toSet();
    for (final (id, session) in await _newSessionContainers()) {
      if (!sessionsWithRyuk.contains(session)) {
        _left.add('Container left: $id');
      }
    }
  }

  Future<List<(String, String)>> _newSessionContainers() async => [
    for (final line in _lines(
      await readOutput('docker', [
        'ps',
        '-a',
        '--filter',
        'label=$_sessionLabel',
        '--format',
        '{{.ID}} {{.Label "$_sessionLabel"}}',
      ]),
    ))
      if (line.split(' ') case [final id, final session]
          when !_state.containersBefore.contains(id))
        (id, session),
  ];

  /// Finds what an ended process left, which has another parent by now.
  Future<void> _endMarkedProcesses() =>
      _attempt('The marked processes could not be checked.', () async {
        for (final identity in await readMarkedProcesses(_state.launcher)) {
          await _quietly(() => endProcessTree(identity));
        }
        for (final identity in await readMarkedProcesses(_state.launcher)) {
          _left.add('Process left: ${identity.pid}');
        }
      });

  Future<void> _confirmEnded() async {
    for (final MapEntry(key: role, value: identity)
        in _state.processes.entries) {
      await _attempt(
        'The ${role.name} process could not be checked.',
        () async {
          if (await _isAlive(identity)) {
            _left.add('Process left: ${role.name} ${identity.pid}');
          }
        },
      );
    }
    if (_mayHaveContainers) {
      await _attempt('The containers could not be checked.', () async {
        final containers = await _ownContainers(_state);
        if (containers.isNotEmpty) {
          _left.add('Containers left: ${containers.join(' ')}');
        }
      });
    }
  }

  Future<bool> _isAlive(ProcessIdentity identity) async =>
      (await readProcessIdentities([identity.pid])).contains(identity);

  Future<bool> _holdsTwice(
    Future<bool> Function() condition,
    Duration limit,
  ) async {
    final time = Stopwatch()..start();
    var successes = 0;
    while (successes < 2) {
      var holds = false;
      await _quietly(() async => holds = await condition());
      if (!holds && time.elapsed >= limit) {
        return false;
      }
      successes = holds ? successes + 1 : 0;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    return true;
  }

  Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (error) {
      _log('$error');
    }
  }

  /// A lookup that fails is never read as nothing left.
  Future<void> _attempt(String left, Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (error) {
      _log('$error');
      _left.add(left);
    }
  }
}

Future<Set<String>> _ownContainers(RunState state) async => {
  if (state.containerIds.isNotEmpty)
    ...await _containerIds([
      for (final id in state.containerIds) ...['--filter', 'id=$id'],
    ]),
  if (state.sessionId case final session?)
    ...await _containerIds(['--filter', 'label=$_sessionLabel=$session']),
};

Future<Set<String>> _containerIds([List<String> filter = const []]) async => {
  ..._lines(await readOutput('docker', ['ps', '-aq', ...filter])),
};

Iterable<String> _lines(String output) => const LineSplitter()
    .convert(output)
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty);
