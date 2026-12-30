/// What [SyncScheduler] is doing. With the network and the number of waiting
/// changes it decides which sync status the app shows.
enum SyncActivity {
  /// Signed out, or stopped after `accountGone` or `appVersionUnsupported`.
  stopped,

  /// In the background, where no timer runs.
  paused,
  idle,

  /// Idle with a live connection.
  connected,
  syncing,

  /// Waiting a random part of the next step after failed rounds.
  backingOff,

  /// Waiting the time the server asked for with `Retry-After`.
  waitingForServer,

  /// The system reports no network.
  waitingForNetwork,
}
