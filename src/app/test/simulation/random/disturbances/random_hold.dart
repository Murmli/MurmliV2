import 'dart:math';

import '../../environment/request_hold.dart';
import '../random_step.dart';

/// The raw values that decide whether the round of one step is held, and where.
typedef RandomHold = ({int occurrence, int point});

/// What a device does while its round is held.
enum HeldRoundAction {
  write,
  secondRound,

  /// Discards the token before it asks for a round.
  fullState,
  signOut,
  restart,

  /// The round ended before the following step.
  none,
}

/// Draws both values for every step, used or not, so that the holds of a seed
/// depend neither on the state of the run nor on its length. It has a sequence
/// of its own, which leaves the steps, the faults and the clocks of the seed as
/// they are.
class RandomHoldGenerator {
  RandomHoldGenerator(int seed) : _random = Random(-seed - rawValues);

  final Random _random;

  RandomHold next() => (
    occurrence: _random.nextInt(rawValues),
    point: _random.nextInt(rawValues),
  );
}

/// Null lets the round run through, which happens in half of the cases.
HoldPoint? pickHold(RandomHold drawn) =>
    drawn.occurrence.isEven ? null : pickTarget(drawn.point, HoldPoint.values);

/// A sign-in also has rounds, but until its first one ended the device cannot
/// write.
bool canHoldRoundOf(RandomAction action) => const {
  RandomAction.synchronize,
  RandomAction.requestFullState,
  RandomAction.sendToBackground,
}.contains(action);

/// How [action] overlaps a held round, [HeldRoundAction.none] if it has to
/// follow it.
HeldRoundAction heldRoundActionOf(RandomAction action) => switch (action) {
  RandomAction.createList ||
  RandomAction.renameList ||
  RandomAction.deleteList ||
  RandomAction.addItem ||
  RandomAction.editItem ||
  RandomAction.setChecked ||
  RandomAction.checkHeld ||
  RandomAction.takeBackCheck ||
  RandomAction.deleteItem ||
  RandomAction.deleteItemHeld ||
  RandomAction.deleteCheckedItems ||
  RandomAction.clearList ||
  RandomAction.undoDeletion ||
  RandomAction.changeCategoryOrder ||
  RandomAction.resetCategoryOrder ||
  RandomAction.setLanguage ||
  RandomAction.setSendErrorReports ||
  RandomAction.createNote ||
  RandomAction.changeNoteTitle ||
  RandomAction.changeNoteStyle ||
  RandomAction.deleteNote => HeldRoundAction.write,
  RandomAction.synchronize ||
  RandomAction.sendToBackground => HeldRoundAction.secondRound,
  RandomAction.requestFullState => HeldRoundAction.fullState,
  RandomAction.signOut => HeldRoundAction.signOut,
  RandomAction.restart => HeldRoundAction.restart,
  RandomAction.openList ||
  RandomAction.attemptRoundOffline ||
  RandomAction.goOffline ||
  RandomAction.comeOnline ||
  RandomAction.signIn => HeldRoundAction.none,
};
