/// The fields of a note that win or lose together.
typedef NoteStyle = ({String? color, double? weight});

const NoteStyle plainNoteStyle = (color: null, weight: null);

typedef NoteRow = ({
  String id,
  String scopeId,
  String title,
  NoteStyle style,
  bool pinned,
});

extension NoteStyleFields on NoteStyle {
  Map<String, Object?> toFields() => {'color': color, 'weight': weight};
}

extension NoteRowJson on NoteRow {
  Map<String, Object?> toJson() => {
    'id': id,
    'scopeId': scopeId,
    'title': title,
    ...style.toFields(),
    'pinned': pinned,
  };
}
