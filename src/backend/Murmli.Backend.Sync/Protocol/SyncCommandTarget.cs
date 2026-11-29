using Murmli.Backend.Sync.DataTypes;

namespace Murmli.Backend.Sync.Protocol;

internal sealed record SyncCommandTarget(Guid ScopeId, string DataType, Guid RecordId, bool IsRootDelete)
{
    public static SyncCommandTarget FromCommand(Guid scopeId, string dataType, Guid recordId, string? kind, bool isScopeRoot) =>
        new(scopeId, dataType, recordId, isScopeRoot && kind == SyncCommandKind.Delete.Key && recordId == scopeId);
}
