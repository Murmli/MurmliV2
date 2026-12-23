import 'dart:async';
import 'dart:io';

import 'sync_simulation/environment.dart';
import 'sync_simulation/processes.dart';

const environmentStartDeadline = Duration(minutes: 5);
const _stopDeadline = Duration(seconds: 90);
const _backendDirectory = '../backend';
const _testProject = 'Murmli.Backend.Api.Tests';

Future<void> main() async {
  final passed = await _run();
  await stdout.flush();
  await stderr.flush();
  exit(passed ? 0 : 1);
}

Future<bool> _run() async {
  try {
    await readOutput('docker', ['version', '--format', '{{.Server.Version}}']);
  } on Exception {
    stderr.writeln(
      'Docker is not reachable. Start Docker Desktop and run the command again.',
    );
    return false;
  }
  final log = StringBuffer();
  var passed = false;
  try {
    passed = await _runInNewEnvironment(log);
  } on Object catch (error, stackTrace) {
    log.writeln('$error\n$stackTrace');
  }
  if (!passed) {
    stderr.write(log);
  }
  return passed;
}

Future<bool> _runInNewEnvironment(StringSink log) async {
  stdout.writeln('Environment: starting');
  final startTime = Stopwatch()..start();
  await _build(log);
  final containersBefore = await _containerIds();
  final dotnetTest = await ChildProcess.start(
    'dotnet',
    [
      'test',
      '--no-build',
      '--project',
      _testProject,
      '--explicit',
      'only',
      '--filter-method',
      '*ServeEnvironment_UntilCancelled_KeepsRunning',
    ],
    workingDirectory: _backendDirectory,
    log: log,
  );
  var passed = false;
  var stopped = false;
  try {
    final urls = await waitForUrls(
      dotnetTest.lines,
      exitCode: dotnetTest.exitCode,
      deadline: environmentStartDeadline - startTime.elapsed,
    );
    if (await findTestHost(dotnetTest.processId) == null) {
      throw const EnvironmentStartException('The test host was not found.');
    }
    stdout.writeln('Environment: ready');
    passed = await _runSimulation(urls, log);
  } finally {
    stopped = await _stop(dotnetTest, containersBefore, log);
  }
  return passed && stopped;
}

Future<void> _build(StringSink log) async {
  final build = await ChildProcess.start(
    'dotnet',
    // Build servers would outlive the command.
    ['build', _testProject, '--disable-build-servers'],
    workingDirectory: _backendDirectory,
    log: log,
  );
  final code = await build.exitCode.timeout(
    environmentStartDeadline,
    onTimeout: () {
      build.kill();
      throw const EnvironmentStartException(
        'The environment was not built before the deadline.',
      );
    },
  );
  await build.drain();
  if (code != 0) {
    throw const EnvironmentStartException(
      'The build of the environment failed.',
    );
  }
}

Future<bool> _runSimulation(SimulationUrls urls, StringSink log) async {
  stdout.writeln('Simulation: running');
  final flutterDirectory = File(Platform.resolvedExecutable)
      .parent
      .parent
      .parent
      .parent
      .uri;
  final simulation = await ChildProcess.start(
    flutterDirectory
        .resolve(Platform.isWindows ? 'flutter.bat' : 'flutter')
        .toFilePath(),
    ['test', '--no-pub', 'test/simulation/convergence_simulation.dart'],
    environment: {
      apiUrlsVariable: urls.apiUrls.join(','),
      controlUrlVariable: '${urls.controlUrl}',
    },
    log: log,
  );
  final passed = await simulation.exitCode == 0;
  await simulation.drain();
  stdout.writeln(passed ? 'Simulation: passed' : 'Simulation: failed');
  return passed;
}

/// Ends only [dotnetTest]: its test host then disposes the containers itself,
/// which it cannot do when the whole process tree is killed.
Future<bool> _stop(
  ChildProcess dotnetTest,
  Set<String> containersBefore,
  StringSink log,
) async {
  int? testHost;
  var containers = <String>{};

  Future<bool> isTestHostGone() async {
    try {
      final found = await findTestHost(dotnetTest.processId);
      testHost = found;
      return found == null;
    } on Object catch (error) {
      log.writeln(error);
      return false;
    }
  }

  Future<bool> areContainersGone() async {
    try {
      containers = (await _containerIds([
        '--filter',
        'label=org.testcontainers.session-id',
      ])).difference(containersBefore);
      return containers.isEmpty;
    } on Object catch (error) {
      log.writeln(error);
      return false;
    }
  }

  await isTestHostGone();
  dotnetTest.kill();
  await isTestHostGone();
  await dotnetTest.drain();

  final stopTime = Stopwatch()..start();
  var cleanChecks = 0;
  while (cleanChecks < 2 && stopTime.elapsed < _stopDeadline) {
    final testHostGone = await isTestHostGone();
    final containersGone = await areContainersGone();
    cleanChecks = testHostGone && containersGone ? cleanChecks + 1 : 0;
    await Future<void>.delayed(const Duration(seconds: 1));
  }
  if (cleanChecks == 2) {
    stdout.writeln('Environment: stopped');
    return true;
  }
  stderr.writeln('The environment could not be confirmed as stopped.');
  if (testHost case final processId?) {
    stderr.writeln('Test host process left: $processId');
  }
  if (containers.isNotEmpty) {
    stderr.writeln('Containers left: ${containers.join(' ')}');
  }
  return false;
}

Future<Set<String>> _containerIds([List<String> filter = const []]) async => {
  ...(await readOutput('docker', [
    'ps',
    '-aq',
    ...filter,
  ])).split('\n').map((line) => line.trim()).where((line) => line.isNotEmpty),
};
