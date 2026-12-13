/// How long a just checked item stays in its open group.
const checkedItemHoldDuration = Duration(milliseconds: 1500);

const deletionUndoDuration = Duration(seconds: 4);
const longerDeletionUndoDuration = Duration(seconds: 10);

/// The snack bar's dismissal timer only starts once this entrance has ended.
const deletionUndoEntrance = Duration(milliseconds: 250);

/// A check stays withdrawable a little longer than the item stays in place,
/// so a tap at the very end still takes it back.
final checkCommandHold =
    checkedItemHoldDuration + const Duration(milliseconds: 500);

/// The deletion stays withdrawable a little longer than its undo is offered.
Duration deletionCommandHold(Duration undoDuration) =>
    undoDuration + deletionUndoEntrance + const Duration(milliseconds: 750);
