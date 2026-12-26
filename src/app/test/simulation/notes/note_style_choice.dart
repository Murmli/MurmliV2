import '../random/random_step.dart';
import 'note_data_type.dart';
import 'note_row.dart';

const List<double> _weights = [0.5, 2, 99.9, 100];

/// Changes the color, the weight or both. The unchanged one stays in the
/// result, because a command has to name both.
({NoteStyle style, String description}) chooseNoteStyle(
  NoteStyle current,
  int content,
) {
  final (changesColor, changesWeight) = pickTarget(content, const [
    (true, false),
    (false, true),
    (true, true),
  ]);
  final otherColors = [
    for (final color in [null, ...noteColors])
      if (color != current.color) color,
  ];
  final otherWeights = [
    for (final weight in _weights)
      if (weight != current.weight) weight,
  ];
  final color = pickTarget(content ~/ 3, otherColors);
  final weight = pickTarget(content ~/ 3 ~/ otherColors.length, otherWeights);
  return (
    style: (
      color: changesColor ? color : current.color,
      weight: changesWeight ? weight : current.weight,
    ),
    description: [
      if (changesColor) 'color ${color ?? 'none'}',
      if (changesWeight) 'weight $weight',
    ].join(', '),
  );
}
