namespace Murmli.Backend.Sync.Accounts;

public sealed record SyncDisplayNameChange(SyncDisplayNameChangeStatus Status, DateTimeOffset? NextChangeAt);
