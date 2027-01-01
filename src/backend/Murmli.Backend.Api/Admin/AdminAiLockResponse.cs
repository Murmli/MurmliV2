namespace Murmli.Backend.Api.Admin;

public sealed record AdminAiLockResponse(bool IsLocked, IReadOnlyList<AdminLockChangeResponse> Changes);
