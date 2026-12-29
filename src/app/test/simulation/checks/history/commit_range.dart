import 'dart:math';

import '../../recording/order/event_span.dart';

/// The ticks between which the server committed a change. Every answer that
/// shows the change or lacks it, and every decision that depends on it, narrows
/// them.
class CommitRange {
  CommitRange(EventSpan span) : _earliest = span.begin, _latest = span.end;

  int _earliest;
  int _latest;

  bool canPrecede(int tick) => _earliest < tick;

  bool canFollow(int tick) => _latest > tick;

  bool canPrecedeCommit(CommitRange other) => _earliest < other._latest;

  void mustPrecede(int tick) => _latest = min(_latest, tick);

  void mustFollow(int tick) => _earliest = max(_earliest, tick);

  void mustPrecedeCommit(CommitRange other) {
    _latest = min(_latest, other._latest);
    other._earliest = max(other._earliest, _earliest);
  }
}
