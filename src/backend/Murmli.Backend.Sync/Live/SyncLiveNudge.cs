namespace Murmli.Backend.Sync.Live;

public sealed record SyncLiveNudge(IReadOnlyList<Guid> AccountIds, Guid? OriginAccountId, Guid? OriginDeviceId) : SyncLiveMessage;
