import 'dart:async';
import 'dart:ffi';
import 'dart:io';

const _controlC = 3;
const _processedInput = 0x0001;
const _standardInputHandle = 0xFFFFFFF6;
const _zeroedMemory = 0x0040;

/// The Ctrl+C of the user as a stream, until [restore] is called.
///
/// In a terminal Ctrl+C is read as a key. On Windows the signal would also end
/// `fvm`, which returns the prompt while the command is still cleaning up. On
/// macOS and Linux it would reach the processes the command has started.
class InterruptConsole {
  InterruptConsole.open() {
    _signal = ProcessSignal.sigint.watch().listen((_) => _controller.add(null));
    if (stdin.hasTerminal) {
      _readKeys();
    }
  }

  final _controller = StreamController<void>();
  late final StreamSubscription<ProcessSignal> _signal;
  StreamSubscription<List<int>>? _keys;
  void Function()? _restoreMode;

  Stream<void> get interrupts => _controller.stream;

  void _readKeys() {
    try {
      _restoreMode = Platform.isWindows
          ? _switchOffConsoleInterrupt()
          : _switchOffTerminalInterrupt();
    } on Exception catch (error) {
      stderr.writeln('Ctrl+C may return early: $error');
      return;
    }
    _keys = stdin.listen((bytes) {
      for (final byte in bytes) {
        if (byte == _controlC) {
          _controller.add(null);
        }
      }
    }, onError: (Object error) => stderr.writeln('$error'));
  }

  Future<void> restore() async {
    // Before the cancelling, which closes the standard input on Windows.
    try {
      _restoreMode?.call();
    } on Exception catch (error) {
      stderr.writeln('The console could not be restored: $error');
    }
    _restoreMode = null;
    await _signal.cancel();
    await _keys?.cancel();
  }
}

/// Returns what puts the terminal back as it was.
void Function() _switchOffTerminalInterrupt() {
  // Throws for `/dev/null`, which `hasTerminal` takes for a terminal. No key
  // would arrive from there.
  final _ = stdin.echoMode;
  final mode = _runStty('-g').trim();
  // Ctrl+Z keeps working, unlike with `-isig`.
  _runStty('-echo -icanon intr undef');
  return () => _runStty(mode);
}

String _runStty(String arguments) {
  // A started process gets a pipe as its input, but stty changes the terminal
  // it reads from.
  final command = ['-c', 'stty $arguments </dev/tty'];
  final result = Process.runSync('/bin/sh', command);
  if (result.exitCode != 0) {
    throw ProcessException(
      '/bin/sh',
      command,
      '${result.stderr}'.trim(),
      result.exitCode,
    );
  }
  return '${result.stdout}';
}

/// Returns what puts the console back as it was.
void Function() _switchOffConsoleInterrupt() {
  final console = _openConsoleInput();
  final echoMode = stdin.echoMode;
  final lineMode = stdin.lineMode;
  final mode = console.readMode();
  // Windows only changes these two in this order, and each changes the mode.
  void restore() {
    stdin.lineMode = lineMode;
    stdin.echoMode = echoMode;
    console.writeMode(mode);
  }

  try {
    stdin.echoMode = false;
    stdin.lineMode = false;
    console.writeMode(console.readMode() & ~_processedInput);
  } on Exception {
    restore();
    rethrow;
  }
  return restore;
}

({int Function() readMode, void Function(int mode) writeMode})
_openConsoleInput() {
  final kernel32 = DynamicLibrary.open('kernel32.dll');
  final getStandardHandle = kernel32
      .lookupFunction<IntPtr Function(Uint32), int Function(int)>(
        'GetStdHandle',
      );
  final getConsoleMode = kernel32
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<Uint32>),
        int Function(int, Pointer<Uint32>)
      >('GetConsoleMode');
  final setConsoleMode = kernel32
      .lookupFunction<Int32 Function(IntPtr, Uint32), int Function(int, int)>(
        'SetConsoleMode',
      );
  final localAlloc = kernel32
      .lookupFunction<
        Pointer<Uint32> Function(Uint32, IntPtr),
        Pointer<Uint32> Function(int, int)
      >('LocalAlloc');
  final localFree = kernel32
      .lookupFunction<
        Pointer<Uint32> Function(Pointer<Uint32>),
        Pointer<Uint32> Function(Pointer<Uint32>)
      >('LocalFree');
  final handle = getStandardHandle(_standardInputHandle);
  return (
    readMode: () {
      final mode = localAlloc(_zeroedMemory, sizeOf<Uint32>());
      if (mode == nullptr) {
        throw const StdinException('LocalAlloc failed.');
      }
      try {
        if (getConsoleMode(handle, mode) == 0) {
          throw const StdinException('GetConsoleMode failed.');
        }
        return mode.value;
      } finally {
        localFree(mode);
      }
    },
    writeMode: (mode) {
      if (setConsoleMode(handle, mode) == 0) {
        throw const StdinException('SetConsoleMode failed.');
      }
    },
  );
}
