import 'dart:convert';
import 'dart:io';

import 'processes.dart';

const _fileAttempts = 10;
const _fileRetryPause = Duration(milliseconds: 100);

final _startTime = RegExp(r'^\d+$');
final _mark = RegExp(r'^[^\x00-\x1f]{1,255}$');
final _containerId = RegExp(r'^[0-9a-f]{12}$');
final _sessionId = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
  r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

enum ProcessRole { build, environment, testHost, flutter }

bool isSessionId(String text) => _sessionId.hasMatch(text);

/// Everything one run of the command has started.
class RunState {
  RunState({
    required this.launcher,
    this.starting,
    Map<ProcessRole, ProcessIdentity>? processes,
    List<String>? containersBefore,
    List<String>? containerIds,
    this.sessionId,
  }) : processes = processes ?? {},
       containersBefore = containersBefore ?? [],
       containerIds = containerIds ?? [];

  final ProcessIdentity launcher;

  /// The role whose process is being started and not yet recorded.
  ProcessRole? starting;
  final Map<ProcessRole, ProcessIdentity> processes;
  final List<String> containersBefore;
  final List<String> containerIds;
  String? sessionId;

  Map<String, Object?> toJson() => {
    'launcher': _identityToJson(launcher),
    'starting': starting?.name,
    'processes': {
      for (final MapEntry(key: role, value: identity) in processes.entries)
        role.name: _identityToJson(identity),
    },
    'containersBefore': containersBefore,
    'containerIds': containerIds,
    'sessionId': sessionId,
  };

  /// Null unless every field is as expected, because what a state names gets
  /// ended.
  static RunState? parse(String source) {
    final Object? json;
    try {
      json = jsonDecode(source);
    } on FormatException {
      return null;
    }
    if (json
        case Map<String, Object?>(length: 6) &&
            {
              'launcher': final Object? launcher,
              'starting': final Object? starting,
              'processes': final Map<String, Object?> processes,
              'containersBefore': final List<Object?> containersBefore,
              'containerIds': final List<Object?> containerIds,
              'sessionId': final Object? sessionId,
            }) {
      final launcherIdentity = _parseIdentity(launcher);
      final identities = <ProcessRole, ProcessIdentity>{};
      for (final MapEntry(:key, :value) in processes.entries) {
        final role = ProcessRole.values.asNameMap()[key];
        final identity = _parseIdentity(value);
        if (role == null || identity == null) {
          return null;
        }
        identities[role] = identity;
      }
      final startingRole = ProcessRole.values.asNameMap()[starting];
      final before = _parseContainerIds(containersBefore);
      final ids = _parseContainerIds(containerIds);
      final isSession =
          sessionId == null || sessionId is String && isSessionId(sessionId);
      if (launcherIdentity == null ||
          starting != null && startingRole == null ||
          before == null ||
          ids == null ||
          !isSession) {
        return null;
      }
      return RunState(
        launcher: launcherIdentity,
        starting: startingRole,
        processes: identities,
        containersBefore: before,
        containerIds: ids,
        sessionId: sessionId as String?,
      );
    }
    return null;
  }
}

/// The recorded processes of [state] that are still [alive], or null while its
/// launcher is, because then the run is not over.
Map<ProcessRole, ProcessIdentity>? selectLeftovers(
  RunState state, {
  required Set<ProcessIdentity> alive,
}) => alive.contains(state.launcher)
    ? null
    : {
        for (final MapEntry(key: role, value: identity)
            in state.processes.entries)
          if (alive.contains(identity)) role: identity,
      };

Map<String, Object> _identityToJson(ProcessIdentity identity) => {
  'pid': identity.pid,
  'startedAt': identity.startedAt,
  'mark': identity.mark,
};

ProcessIdentity? _parseIdentity(Object? json) => switch (json) {
  Map<String, Object?>(length: 3) &&
          {
            'pid': final int processId,
            'startedAt': final String startedAt,
            'mark': final String mark,
          }
      when processId > 0 &&
          _startTime.hasMatch(startedAt) &&
          _mark.hasMatch(mark) =>
    (pid: processId, startedAt: startedAt, mark: mark),
  _ => null,
};

List<String>? _parseContainerIds(List<Object?> json) {
  final ids = [
    for (final id in json)
      if (id is String && _containerId.hasMatch(id)) id,
  ];
  return ids.length == json.length ? ids : null;
}

/// Windows refuses to read, replace or delete a state file while another
/// command has it open, so each is tried again for about a second.
class RunStateFile {
  RunStateFile(this.path);

  final String path;

  static List<RunStateFile> all(Directory directory) => [
    if (directory.existsSync())
      for (final entry in directory.listSync())
        if (entry is File && entry.path.endsWith('.json'))
          RunStateFile(entry.path),
  ];

  /// Null when the file is gone.
  ({String source, DateTime written})? read() {
    final file = File(path);
    try {
      return _retrying(
        () => (
          source: utf8.decode(file.readAsBytesSync(), allowMalformed: true),
          written: file.lastModifiedSync(),
        ),
      );
    } on PathNotFoundException {
      return null;
    }
  }

  /// Renaming keeps a reader from ever seeing half a state.
  void write(RunState state) {
    final written = File('$path.tmp')
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(state.toJson()), flush: true);
    _retrying(() => written.renameSync(path));
  }

  void delete() => _retrying(() {
    final file = File(path);
    if (file.existsSync()) {
      file.deleteSync();
    }
  });

  /// Renames a damaged file, so that no later start reads it, and returns its
  /// new path.
  String setAside() {
    final damaged = '$path.damaged';
    _retrying(() => File(path).renameSync(damaged));
    return damaged;
  }

  T _retrying<T>(T Function() action) {
    for (var attempt = 1; ; attempt++) {
      try {
        return action();
      } on PathAccessException {
        if (attempt == _fileAttempts) {
          rethrow;
        }
        sleep(_fileRetryPause);
      }
    }
  }
}
