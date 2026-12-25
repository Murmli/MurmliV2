import 'dart:math';

const _rawValues = 1 << 32;
const _maxClockAdvanceMilliseconds = 8000;
const _maxLists = 8;

/// The raw values of one step. What they mean depends on the state of the run.
typedef RandomStep = ({
  int device,
  Duration clockAdvance,
  int action,
  int target,
  int content,
});

/// Taking back a check and undoing a deletion are possible only for seconds,
/// hence their high weights.
enum RandomAction {
  createList(weight: 1),
  openList(weight: 1),
  renameList(weight: 1),
  deleteList(weight: 1),
  addItem(weight: 6),
  editItem(weight: 5),
  setChecked(weight: 5),
  checkHeld(weight: 5),
  takeBackCheck(weight: 30),
  deleteItem(weight: 1),
  deleteItemHeld(weight: 3),
  deleteCheckedItems(weight: 2),
  clearList(weight: 1),
  undoDeletion(weight: 40),
  changeCategoryOrder(weight: 1),
  resetCategoryOrder(weight: 1),
  setLanguage(weight: 1),
  setSendErrorReports(weight: 1),
  synchronize(weight: 6),
  requestFullState(weight: 1),
  attemptRoundOffline(weight: 1),
  goOffline(weight: 1),
  comeOnline(weight: 2),
  sendToBackground(weight: 6),
  restart(weight: 1),
  signOut(weight: 1),
  signIn(weight: 3);

  const RandomAction({required this.weight});

  final int weight;
}

/// What decides which actions a device can perform. An item whose check is
/// held does not count as unchecked.
typedef DeviceCondition = ({
  bool isSignedIn,
  bool isOffline,
  int listCount,
  bool hasItem,
  bool hasUncheckedItem,
  bool hasCheckedItem,
  bool isUndoOffered,
  bool isTakeBackOffered,
});

Set<RandomAction> possibleActions(DeviceCondition condition) => {
  RandomAction.restart,
  if (condition.isOffline) RandomAction.comeOnline else RandomAction.goOffline,
  if (!condition.isSignedIn) ...{
    if (!condition.isOffline) RandomAction.signIn,
  } else ...{
    RandomAction.signOut,
    RandomAction.changeCategoryOrder,
    RandomAction.resetCategoryOrder,
    RandomAction.setLanguage,
    RandomAction.setSendErrorReports,
    if (condition.isOffline)
      RandomAction.attemptRoundOffline
    else ...{
      RandomAction.synchronize,
      RandomAction.requestFullState,
      RandomAction.sendToBackground,
    },
    if (condition.listCount < _maxLists) RandomAction.createList,
    if (condition.listCount > 0) ...{
      RandomAction.openList,
      RandomAction.renameList,
      RandomAction.deleteList,
      RandomAction.addItem,
    },
    if (condition.hasItem) ...{
      RandomAction.editItem,
      RandomAction.setChecked,
      RandomAction.deleteItem,
      RandomAction.deleteItemHeld,
      RandomAction.clearList,
    },
    if (condition.hasUncheckedItem) RandomAction.checkHeld,
    if (condition.hasCheckedItem) RandomAction.deleteCheckedItems,
    if (condition.isTakeBackOffered) RandomAction.takeBackCheck,
    if (condition.isUndoOffered) RandomAction.undoDeletion,
  },
};

/// Draws every value of a step, used or not, so that the steps of a seed
/// depend neither on the state of the run nor on its length.
class RandomStepGenerator {
  RandomStepGenerator(int seed) : _random = Random(seed);

  final Random _random;

  RandomStep next() => (
    device: _random.nextInt(_rawValues),
    clockAdvance: Duration(
      milliseconds: _random.nextInt(_maxClockAdvanceMilliseconds + 1),
    ),
    action: _random.nextInt(_rawValues),
    target: _random.nextInt(_rawValues),
    content: _random.nextInt(_rawValues),
  );
}

RandomAction pickAction(int value, {required Set<RandomAction> possible}) =>
    pickTarget(value, [
      for (final action in RandomAction.values)
        if (possible.contains(action))
          for (var share = 0; share < action.weight; share++) action,
    ]);

T pickTarget<T>(int value, List<T> targets) => targets[value % targets.length];
