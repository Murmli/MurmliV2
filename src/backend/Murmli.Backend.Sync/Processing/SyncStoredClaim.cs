using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Sync.Processing;

internal sealed record SyncStoredClaim(
    SyncResultStatus Status,
    string? Reason,
    string? Cause,
    string Kind,
    Guid ScopeId,
    string DataType,
    Guid RecordId
);
