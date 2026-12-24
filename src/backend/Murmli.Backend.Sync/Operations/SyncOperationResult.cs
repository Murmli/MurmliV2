namespace Murmli.Backend.Sync.Operations;

public sealed record SyncOperationResult(string? Rejection, bool IsRepetition);
