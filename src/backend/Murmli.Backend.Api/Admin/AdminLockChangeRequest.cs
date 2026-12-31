namespace Murmli.Backend.Api.Admin;

public sealed record AdminLockChangeRequest(Guid? AccountId, bool? IsLocked, string? Reason);
