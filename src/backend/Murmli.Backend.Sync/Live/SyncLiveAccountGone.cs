namespace Murmli.Backend.Sync.Live;

public sealed record SyncLiveAccountGone(Guid AccountId) : SyncLiveMessage;
