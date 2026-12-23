namespace Murmli.Backend.Sync.Operations;

// A repetition has to carry the same kind, scope and record again, so none of them may be made up for a single call
public sealed record SyncOperation(Guid AccountId, Guid OperationId, string Kind, Guid ScopeId, Guid RecordId, DateTimeOffset StartedAt);
