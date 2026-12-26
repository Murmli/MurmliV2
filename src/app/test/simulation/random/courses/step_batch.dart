import 'dart:collection';

import '../account_deletion/random_account_deletion.dart';
import '../random_step.dart';
import '../server_restore/random_server_restore.dart';
import 'drawn_step.dart';

const _stepsPerBatch = 6;

/// Steps whose devices act at the same time.
class StepBatch {
  StepBatch(this.steps, {this.databaseEvent, this.accountDeletion});

  final List<DrawnStep> steps;

  /// What the server does before the batch.
  final DatabaseEvent? databaseEvent;

  /// The deletion of the account before the batch.
  final RandomAccountDeletion? accountDeletion;

  int get firstNumber => steps.first.number;

  int get lastNumber => steps.last.number;

  /// The clocks move only before the batch, so this is the sum of all steps.
  Duration get clockAdvance =>
      steps.fold(Duration.zero, (sum, drawn) => sum + drawn.step.clockAdvance);

  bool get hasClockJump => steps.any((drawn) => drawn.hasClockJump);

  /// The steps of one of the [devices], in their order.
  List<DrawnStep> stepsOf<T>(T device, List<T> devices) => [
    for (final drawn in steps)
      if (pickTarget(drawn.step.device, devices) == device) drawn,
  ];
}

/// The last batch takes what is left. If the snapshot and the restore fall into
/// one batch, the restore waits for the next, and so does the deletion of the
/// account if the clocks jump before the batch.
Iterable<StepBatch> batchesOf(Iterable<DrawnStep> steps) sync* {
  final events = Queue<DatabaseEvent>();
  RandomAccountDeletion? waitingDeletion;
  var batch = <DrawnStep>[];
  StepBatch takeBatch() {
    events.addAll(batch.map((drawn) => drawn.databaseEvent).nonNulls);
    final deletion =
        waitingDeletion ??
        batch.map((drawn) => drawn.accountDeletion).nonNulls.firstOrNull;
    final mustWait = batch.any((drawn) => drawn.hasClockJump);
    waitingDeletion = mustWait ? deletion : null;
    return StepBatch(
      batch,
      databaseEvent: events.isEmpty ? null : events.removeFirst(),
      accountDeletion: mustWait ? null : deletion,
    );
  }

  for (final step in steps) {
    batch.add(step);
    if (batch.length == _stepsPerBatch) {
      yield takeBatch();
      batch = [];
    }
  }
  if (batch.isNotEmpty) {
    yield takeBatch();
  }
}
