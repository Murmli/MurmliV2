import '../random_step.dart';
import 'drawn_step.dart';

const _stepsPerBatch = 6;

/// Steps whose devices act at the same time.
class StepBatch {
  StepBatch(this.steps);

  final List<DrawnStep> steps;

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

/// The last batch takes what is left.
Iterable<StepBatch> batchesOf(Iterable<DrawnStep> steps) sync* {
  var batch = <DrawnStep>[];
  for (final step in steps) {
    batch.add(step);
    if (batch.length == _stepsPerBatch) {
      yield StepBatch(batch);
      batch = [];
    }
  }
  if (batch.isNotEmpty) {
    yield StepBatch(batch);
  }
}
