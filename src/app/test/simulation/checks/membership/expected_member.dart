/// The row of a member at the server. All copies of a membership share it, so
/// that an answer tells every one of them the id.
class MemberEntry {
  /// After a rejoin the entry may still be the [former] one.
  MemberEntry({this.former});

  final FormerEntry? former;
  String? _memberId;

  /// Null until an answer names the member.
  String? get memberId =>
      _memberId ?? ((former?.isKept ?? false) ? former!.entry.memberId : null);

  bool mayHave(String memberId) {
    if (this.memberId case final known?) {
      return known == memberId;
    }
    final formerId = former?.entry.memberId;
    return formerId == null ||
        (memberId == formerId
            ? former!.isKept != false
            : former!.isKept != true);
  }

  /// Whether nothing has told yet if the entry with the [formerId] stayed.
  bool mayHaveKept(String? formerId) =>
      formerId != null &&
      memberId == null &&
      former?.isKept == null &&
      former?.entry.memberId == formerId;

  void learnId(String memberId) {
    _memberId = memberId;
    if (former?.entry.memberId case final formerId?) {
      former!.isKept = memberId == formerId;
    }
  }
}

/// The [entry] of somebody who is no longer in the list.
class FormerEntry {
  FormerEntry(this.entry, {required this.isKept});

  final MemberEntry entry;

  /// Whether the server still has the row. Null while no answer has shown it
  /// and nothing demands either.
  bool? isKept;
}

class ExpectedMember {
  ExpectedMember(this.userName, {required this.role, required this.name});

  String userName;
  String role;

  /// Another member accepted the list from this one.
  var hasHandedOver = false;

  /// Null while no answer has named the user.
  String? name;

  /// The name a change that is under way may not have replaced here yet.
  String? replacedName;

  var entry = MemberEntry();

  /// Null for an active member.
  FormerEntry? former;
  var isOwnershipOffered = false;

  bool get isActive => former == null;

  bool hasName(String name) => name == this.name || name == replacedName;

  ExpectedMember copy() => ExpectedMember(userName, role: role, name: name)
    ..hasHandedOver = hasHandedOver
    ..replacedName = replacedName
    ..entry = entry
    ..former = former
    ..isOwnershipOffered = isOwnershipOffered;
}

/// How the members an answer names compare with one state of a list.
class MembersReading {
  const MembersReading({
    required this.problems,
    required this.ids,
    required this.keptEntries,
  });

  final List<String> problems;

  /// What the answer tells if it describes that state.
  final Map<MemberEntry, String> ids;
  final Map<FormerEntry, bool> keptEntries;

  void learn() {
    ids.forEach((entry, memberId) => entry.learnId(memberId));
    keptEntries.forEach((former, isKept) => former.isKept = isKept);
  }

  /// What both tell.
  MembersReading sharedWith(MembersReading other) => MembersReading(
    problems: problems,
    ids: _shared(ids, other.ids),
    keptEntries: _shared(keptEntries, other.keptEntries),
  );
}

Map<K, V> _shared<K, V>(Map<K, V> first, Map<K, V> second) => {
  for (final MapEntry(:key, :value) in first.entries)
    if (second[key] == value) key: value,
};
