namespace Murmli.Backend.Api.Admin;

public sealed record AdminLockChangeResponse(bool IsLocked, string Reason, long ChangedAt, string? ChangedBy);
