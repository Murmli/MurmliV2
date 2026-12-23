import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/output.dart';

void main() {
  const jsonWebToken = 'eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiJhIn0.c2lnbmF0dXJl';
  const sessionToken = 'simulation-session-0a1b2c3d';

  String errorLine(String error) => jsonEncode({
    'type': 'error',
    'error': error,
    'stackTrace': 'convergence.dart 1:1',
    'isFailure': true,
  });

  group('maskTokens', () {
    test('a JSON web token inside a longer line is replaced', () {
      expect(
        maskTokens('Authorization: Bearer $jsonWebToken, retrying'),
        'Authorization: Bearer <token>, retrying',
      );
    });

    test('a session token inside a longer line is replaced', () {
      expect(
        maskTokens('session $sessionToken expired'),
        'session <token> expired',
      );
    });

    test('tokens inside a JSON string are replaced', () {
      expect(
        maskTokens('{"token":"$jsonWebToken","session":"$sessionToken"}'),
        '{"token":"<token>","session":"<token>"}',
      );
    });

    test('an ordinary line stays unchanged', () {
      const line = 'GET /v1/users/me 200 in 12 ms, trace id 0af7651916cd43dd';

      expect(maskTokens(line), line);
    });
  });

  group('TestEvent.parse', () {
    test('an error event becomes its error text with stack trace', () {
      final event = TestEvent.parse(errorLine('Devices a and b differ:'));

      expect(event.text, 'Devices a and b differ:\nconvergence.dart 1:1');
      expect(event.error, 'Devices a and b differ:');
    });

    test('a print event becomes its message', () {
      final event = TestEvent.parse(
        jsonEncode({'type': 'print', 'message': 'device a: round done'}),
      );

      expect(event.text, 'device a: round done');
      expect(event.error, isNull);
    });

    test('a plain line stays as it is', () {
      final event = TestEvent.parse('lib/main.dart:1:1: Error: not found');

      expect(event.text, 'lib/main.dart:1:1: Error: not found');
      expect(event.error, isNull);
    });
  });

  group('provesPass', () {
    // Lines of `flutter test --reporter json`.
    const loading =
        '{"testID":1,"result":"success","skipped":false,"hidden":true,'
        '"type":"testDone","time":2312}';
    const passed =
        '{"testID":3,"result":"success","skipped":false,"hidden":false,'
        '"type":"testDone","time":2323}';
    const skipped =
        '{"testID":3,"result":"success","skipped":true,"hidden":false,'
        '"type":"testDone","time":1175}';
    const succeeded = '{"success":true,"type":"done","time":2344}';
    const failed = '{"success":false,"type":"done","time":2344}';

    bool proves(List<String> lines) =>
        provesPass([for (final line in lines) TestEvent.parse(line)]);

    test('a passed test and a successful end prove it', () {
      expect(proves([loading, passed, succeeded]), isTrue);
    });

    for (final (description, lines) in [
      ('a run that only loaded its file', [loading, succeeded]),
      ('a run that skipped its test', [loading, skipped, succeeded]),
      ('a passed test without an end', [loading, passed]),
      ('a passed test with a failed end', [loading, passed, failed]),
    ]) {
      test('$description proves nothing', () {
        expect(proves(lines), isFalse);
      });
    }
  });

  group('RunLog', () {
    test('after a failed write it keeps the tail and reports it once', () {
      final errors = _RecordingStdout(hasTerminal: false);
      final file = _FullDiskFile();
      IOOverrides.runZoned(
        () {
          RunLog('full/run.log')
            ..add('first')
            ..add('second $sessionToken')
            ..close();
        },
        createFile: (_) => file,
        stderr: () => errors,
      );

      expect(file.writeAttempts, 1);
      expect(
        errors.text.toString(),
        'The log full/run.log is incomplete: No space left\n',
      );
    });
  });

  group('ProgressLine', () {
    String written({required bool hasTerminal, required bool transient}) {
      final output = _RecordingStdout(hasTerminal: hasTerminal);
      IOOverrides.runZoned(
        () => ProgressLine('Environment: stopping', transient: transient).end(),
        stdout: () => output,
      );
      return output.text.toString();
    }

    test('without a terminal a lasting line is printed once', () {
      expect(
        written(hasTerminal: false, transient: false),
        'Environment: stopping\n',
      );
    });

    test('without a terminal a transient line prints nothing', () {
      expect(written(hasTerminal: false, transient: true), isEmpty);
    });

    test('in a terminal a transient line is blanked again', () {
      const line = 'Environment: stopping';

      expect(
        written(hasTerminal: true, transient: true),
        '$line\r${' ' * line.length}\r',
      );
    });
  });

  group('failureText', () {
    test('all error texts follow each other in order, masked', () {
      final events = [
        TestEvent.parse(errorLine('first $sessionToken')),
        TestEvent.parse('a plain line'),
        TestEvent.parse(errorLine('second')),
      ];

      expect(failureText(events: events), 'first <token>\nsecond');
    });

    test('without an error event the last 20 lines are returned, masked', () {
      final events = [
        for (var number = 1; number <= 24; number++)
          TestEvent.parse('line $number'),
        TestEvent.parse('token $jsonWebToken'),
      ];

      expect(failureText(events: events).split('\n'), [
        for (var number = 6; number <= 24; number++) 'line $number',
        'token <token>',
      ]);
    });
  });
}

class _FullDiskFile implements File, RandomAccessFile {
  var writeAttempts = 0;

  @override
  Directory get parent => Directory.systemTemp;

  @override
  RandomAccessFile openSync({FileMode mode = FileMode.read}) => this;

  @override
  void writeStringSync(String string, {Encoding encoding = utf8}) {
    writeAttempts++;
    throw const FileSystemException('No space left');
  }

  @override
  void closeSync() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingStdout implements Stdout {
  _RecordingStdout({required this.hasTerminal});

  @override
  final bool hasTerminal;

  final text = StringBuffer();

  @override
  void write(Object? object) => text.write(object);

  @override
  void writeln([Object? object = '']) => text.write('$object\n');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
