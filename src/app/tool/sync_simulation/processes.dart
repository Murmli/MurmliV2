import 'dart:async';
import 'dart:convert';
import 'dart:io';

const _commandLimit = Duration(seconds: 15);
const _outputLimit = Duration(seconds: 10);
const _testHostName = 'Murmli.Backend.Api.Tests.exe';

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
              _lines.add(line);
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
  final _lines = StreamController<String>.broadcast();
  late final Future<void> _outputClosed;

  int get processId => _process.pid;

  Future<int> get exitCode => _process.exitCode;

  Stream<String> get lines => _lines.stream;

  void kill() => _process.kill();

  /// Gives up after a while, because a surviving child of the process keeps
  /// the pipes open.
  Future<void> drain() => _outputClosed.timeout(_outputLimit, onTimeout: () {});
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

Future<int?> findTestHost(int parentProcessId) async {
  if (!Platform.isWindows) {
    throw UnsupportedError('The test host can only be found on Windows.');
  }
  final answer = await readOutput('powershell', [
    '-NoProfile',
    '-NonInteractive',
    '-Command',
    "Get-CimInstance Win32_Process -Filter 'ParentProcessId=$parentProcessId "
        "OR ProcessId=$pid' | ForEach-Object "
        r"{ '{0}|{1}|{2}' -f $_.ProcessId, $_.ParentProcessId, $_.Name }",
  ]);
  final processes = [
    for (final line in const LineSplitter().convert(answer))
      if (line.split('|') case [final processId, final parentId, final name])
        (
          processId: int.parse(processId),
          parentId: int.parse(parentId),
          name: name,
        ),
  ];
  if (!processes.any((process) => process.processId == pid)) {
    throw StateError('The process query did not list its own caller.');
  }
  for (final process in processes) {
    if (process.parentId == parentProcessId && process.name == _testHostName) {
      return process.processId;
    }
  }
  return null;
}
