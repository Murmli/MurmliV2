({List<int> removedIndices, List<int> insertedIndices}) diffIds(
  List<String> previousIds,
  List<String> nextIds,
) {
  final nextIndexById = {for (final (index, id) in nextIds.indexed) id: index};
  final keptPreviousIndices = [
    for (final (index, id) in previousIds.indexed)
      if (nextIndexById.containsKey(id)) index,
  ];
  final stablePositions = _longestIncreasingSubsequence([
    for (final index in keptPreviousIndices) nextIndexById[previousIds[index]]!,
  ]);
  final stableIds = {
    for (final position in stablePositions)
      previousIds[keptPreviousIndices[position]],
  };
  return (
    removedIndices: [
      for (var index = previousIds.length - 1; index >= 0; index--)
        if (!stableIds.contains(previousIds[index])) index,
    ],
    insertedIndices: [
      for (final (index, id) in nextIds.indexed)
        if (!stableIds.contains(id)) index,
    ],
  );
}

Set<int> _longestIncreasingSubsequence(List<int> values) {
  final tailPositions = <int>[];
  final predecessors = List<int>.filled(values.length, -1);
  for (var position = 0; position < values.length; position++) {
    var low = 0;
    var high = tailPositions.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (values[tailPositions[middle]] < values[position]) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    if (low > 0) {
      predecessors[position] = tailPositions[low - 1];
    }
    if (low == tailPositions.length) {
      tailPositions.add(position);
    } else {
      tailPositions[low] = position;
    }
  }
  final subsequence = <int>{};
  var cursor = tailPositions.isEmpty ? -1 : tailPositions.last;
  while (cursor != -1) {
    subsequence.add(cursor);
    cursor = predecessors[cursor];
  }
  return subsequence;
}
