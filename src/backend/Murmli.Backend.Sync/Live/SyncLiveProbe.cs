namespace Murmli.Backend.Sync.Live;

public sealed record SyncLiveProbe(Guid InstanceId, Guid ProbeId) : SyncLiveMessage;
