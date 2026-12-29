import 'dart:math';

import '../../recording/order/event_span.dart';
import 'commit_range.dart';

/// Whether an answer or operation found a list.
enum ScopePresence { notYet, present, gone }

/// The creation or deletion of a list by a command. Unlike the operations it
/// has no known place among the states of a history, only the states during
/// which it can have happened.
class ScopeChange {
  ScopeChange({required this.userName, required EventSpan span})
    : range = CommitRange(span);

  final String userName;
  final CommitRange range;
  var _firstState = 0;
  int? _lastState;

  bool canHappenIn(int state) =>
      state >= _firstState && (_lastState == null || state <= _lastState!);

  bool canHappenFrom(int state) => _lastState == null || state <= _lastState!;

  void mustHappenIn({int? first, int? last}) {
    _firstState = max(_firstState, first ?? 0);
    if (last != null) {
      _lastState = min(_lastState ?? last, last);
    }
  }
}
