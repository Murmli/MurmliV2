namespace Murmli.Backend.Api.Admin;

public sealed record AdminRoleResponse(bool HasAdminRole, IReadOnlyList<AdminRoleChangeResponse> Changes);
