import 'package:app/app/core/identifiers/new_uuid.dart';
import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../checks/expected_rows.dart';
import '../../environment/accounts/simulated_user.dart';
import '../../environment/simulation_clock.dart';
import '../../environment/simulation_environment.dart';
import '../../notes/note_labels.dart';
import '../../notes/note_row.dart';
import '../../notes/note_style_choice.dart';
import '../../recording/sync_book.dart';
import '../random_step.dart';
import 'random_server_event.dart';

typedef PlannedServerEvent = ({
  ServerEventKind kind,
  String description,
  SyncRequestCommand command,
});

/// Turns random events into notes the server writes for the current account of
/// one user.
class ServerEvents {
  /// Reads only answers recorded from now on, because those before may belong to
  /// an account deleted since.
  ServerEvents({
    required this._environment,
    required this._clock,
    required this._book,
    required this._user,
    required this._labels,
  }) : _readExchangeCount = _book.exchanges.length;

  final SimulationEnvironment _environment;
  final SimulationClock _clock;
  final SyncBook _book;
  final SimulatedUser _user;
  final NoteLabels _labels;

  /// Also the notes deleted since, whose changes the server has to ignore.
  final _knownNoteIds = <String>{};
  String? _personalScopeId;
  int _readExchangeCount;
  var _createdNoteCount = 0;
  var _titleChangeCount = 0;

  /// Makes the notes that answers name since the last call possible targets.
  void readAnswers() {
    for (final exchange in _book.exchanges.skip(_readExchangeCount)) {
      if (exchange.userName != _user.name) {
        continue;
      }
      for (final block
          in exchange.response?.scopes ?? const <SyncScopeBlock>[]) {
        if (block.kind != personalKind) {
          continue;
        }
        _personalScopeId = block.scopeId;
        _knownNoteIds.addAll([
          for (final record in block.records)
            if (record.dataType == testNote) record.id,
        ]);
      }
    }
    _readExchangeCount = _book.exchanges.length;
  }

  /// Null if nothing is possible.
  PlannedServerEvent? plan(RandomServerEvent event) {
    // Their order is that of their creation, the same in two runs of a seed.
    final targets = _labels.noteIds.where(_knownNoteIds.contains).toList();
    final kind = pickServerEventKind(
      event.kind,
      createdNoteCount: _createdNoteCount,
      hasTarget: targets.isNotEmpty,
    );
    if (kind == null) {
      return null;
    }
    // A creation has no target.
    late final noteId = pickTarget(event.target, targets);
    late final label = _labels.labelOf(noteId);
    PlannedServerEvent change(
      String description,
      Map<String, Object?> fields,
    ) => (
      kind: kind,
      description: '$label: $description',
      command: _commandOf('setFields', noteId, fields),
    );
    final pinned = event.content.isEven;
    final pinnedDescription = pinned ? 'pinned' : 'not pinned';

    switch (kind) {
      case ServerEventKind.createNote:
        return _planCreation(event.content);
      case ServerEventKind.changeNoteTitle:
        final title = _nextTitle(noteId);
        return change('title "$title"', {'title': title});
      case ServerEventKind.changeNoteStyle:
        final (:style, :description) = chooseNoteStyle(
          plainNoteStyle,
          event.content,
        );
        return change('style $description', style.toFields());
      case ServerEventKind.changeNotePinned:
        return change(pinnedDescription, {'pinned': pinned});
      case ServerEventKind.changeNoteTitleAndPinned:
        final title = _nextTitle(noteId);
        return change('title "$title", $pinnedDescription', {
          'title': title,
          'pinned': pinned,
        });
      case ServerEventKind.deleteNote:
        return (
          kind: kind,
          description: 'delete $label',
          command: _commandOf('delete', noteId, null),
        );
    }
  }

  Future<RecordedResult> run(PlannedServerEvent event) async {
    final (kind: _, :description, :command) = event;
    final (:status, :reason, :cause) = await _environment.writeOnServer(
      subject: _user.subject,
      command: command,
    );
    if (status != SyncResultStatus.applied &&
        status != SyncResultStatus.ignored) {
      fail(
        'The write of the server ($description) was '
        '${[status.name, ?reason, ?cause].join(' ')}',
      );
    }
    return RecordedResult(command: command, status: status, reason: null);
  }

  PlannedServerEvent _planCreation(int content) {
    final number = _labels.takeNumber();
    final noteId = newUuid();
    final choice = content.isEven
        ? null
        : chooseNoteStyle(plainNoteStyle, content ~/ 2);
    _labels.register(noteId, number);
    _knownNoteIds.add(noteId);
    _createdNoteCount++;
    return (
      kind: ServerEventKind.createNote,
      description:
          'create note $number${choice == null ? '' : ': ${choice.description}'}',
      command: _commandOf('create', noteId, {
        'title': 'Note $number from the server',
        ...?choice?.style.toFields(),
      }),
    );
  }

  String _nextTitle(String noteId) =>
      'Note ${_labels.numberOf(noteId)} changed by the server '
      '${++_titleChangeCount}';

  /// The server chooses its own command id, so this one only tells the checks
  /// the writes apart. Its clock stands still until the write is done.
  SyncRequestCommand _commandOf(
    String kind,
    String noteId,
    Map<String, Object?>? fields,
  ) => SyncRequestCommand(
    id: 'server write ${newUuid()}',
    kind: kind,
    scopeId: _personalScopeId!,
    dataType: testNote,
    recordId: noteId,
    time: _clock.now.millisecondsSinceEpoch,
    fields: fields,
  );
}
