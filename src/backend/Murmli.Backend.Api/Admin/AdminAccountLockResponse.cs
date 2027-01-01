namespace Murmli.Backend.Api.Admin;

public sealed record AdminAccountLockResponse(bool IsLocked, bool HasAdminRole, IReadOnlyList<AdminLockChangeResponse> Changes);
