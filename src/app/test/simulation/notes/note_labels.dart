/// Numbers the notes of a run, because their ids differ between two runs of a
/// seed.
class NoteLabels {
  final _numbers = <String, int>{};

  /// Also counts a note whose creation is still running.
  var _count = 0;

  /// In the order of [register].
  Iterable<String> get noteIds => _numbers.keys;

  int takeNumber() => ++_count;

  void register(String noteId, int number) => _numbers[noteId] = number;

  int numberOf(String noteId) => _numbers[noteId]!;

  String labelOf(String noteId) => 'note ${numberOf(noteId)}';
}
