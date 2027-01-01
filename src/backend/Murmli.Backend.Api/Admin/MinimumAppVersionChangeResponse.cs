namespace Murmli.Backend.Api.Admin;

public sealed record MinimumAppVersionChangeResponse(string? OldVersion, string? NewVersion, string Reason, long ChangedAt, string? ChangedBy);
