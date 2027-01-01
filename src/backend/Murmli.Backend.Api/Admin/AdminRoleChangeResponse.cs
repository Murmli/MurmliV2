namespace Murmli.Backend.Api.Admin;

public sealed record AdminRoleChangeResponse(bool IsGranted, long ChangedAt, string? ChangedBy);
