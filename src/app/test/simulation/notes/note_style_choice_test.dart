import 'package:app/app/core/sync/data_types/sync_command_kind.dart';
import 'package:flutter_test/flutter_test.dart';

import 'note_data_type.dart';
import 'note_row.dart';
import 'note_style_choice.dart';

void main() {
  const NoteStyle current = (color: 'red', weight: 2);
  final styles = [
    for (var content = 0; content < 100; content++)
      chooseNoteStyle(current, content).style,
  ];

  test('a choice changes the color, the weight or both', () {
    expect(
      {
        for (final (:color, :weight) in styles)
          (color != current.color, weight != current.weight),
      },
      {(true, false), (false, true), (true, true)},
    );
  });

  test('the choices reach every other color and none', () {
    expect(
      {for (final style in styles) style.color},
      {'red', 'green', 'blue', null},
    );
  });

  test('every choice keeps the limits of the data type', () {
    for (final style in styles) {
      expect(
        () => const NoteDataType().checkLimits(
          SyncCommandKind.setFields,
          style.toFields(),
        ),
        returnsNormally,
      );
    }
  });
}
