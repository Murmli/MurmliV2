import 'dart:convert';
import 'dart:io';

import 'processes.dart';

final _startTime = RegExp(r'^\d+$');
final _processName = RegExp(r'^[^\x00-\x1f]{1,255}$');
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
    Map<ProcessRole, ProcessIdentity>? processes,
    List<String>? containersBefore,
    List<String>? containerIds,
    this.sessionId,
  }) : processes = processes ?? {},
       containersBefore = containersBefore ?? [],
       containerIds = containerIds ?? [];

  final ProcessIdentity launcher;
  final Map<ProcessRole, ProcessIdentity> processes;
  final List<String> containersBefore;
  final List<String> containerIds;
  String? sessionId;

  Map<String, Object?> toJson() => {
    'launcher': _identityToJson(launcher),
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
        case Map<String, Object?>(length: 5) &&
            {
              'launcher': final Object? launcher,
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
      final before = _parseContainerIds(containersBefore);
      final ids = _parseContainerIds(containerIds);
      final isSession =
          sessionId == null || sessionId is String && isSessionId(sessionId);
      if (launcherIdentity == null ||
          before == null ||
          ids == null ||
          !isSession) {
        return null;
      }
      return RunState(
        launcher: launcherIdentity,
        processes: identities,
        containersBefore: before,
        containerIds: ids,
        sessionId: sessionId as String?,
      );
    }
    return null;
  }
}

Map<String, Object> _identityToJson(ProcessIdentity identity) => {
  'pid': identity.pid,
  'startedAt': identity.startedAt,
  'name': identity.name,
};

ProcessIdentity? _parseIdentity(Object? json) => switch (json) {
  Map<String, Object?>(length: 3) &&
          {
            'pid': final int processId,
            'startedAt': final String startedAt,
            'name': final String name,
          }
      when processId > 0 &&
          _startTime.hasMatch(startedAt) &&
          _processName.hasMatch(name) =>
    (pid: processId, startedAt: startedAt, name: name),
  _ => null,
};

List<String>? _parseContainerIds(List<Object?> json) {
  final ids = [
    for (final id in json)
      if (id is String && _containerId.hasMatch(id)) id,
  ];
  return ids.length == json.length ? ids : null;
}

class RunStateFile {
  RunStateFile(this.path);

  final String path;

  static List<RunStateFile> all(Directory directory) => [
    if (directory.existsSync())
      for (final entry in directory.listSync())
        if (entry is File && entry.path.endsWith('.json'))
          RunStateFile(entry.path),
  ];

  /// Renaming keeps a reader from ever seeing half a state.
  void write(RunState state) {
    File('$path.tmp')
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(state.toJson()), flush: true)
      ..renameSync(path);
  }

  void delete() {
    final file = File(path);
    if (file.existsSync()) {
      file.deleteSync();
    }
  }
}
