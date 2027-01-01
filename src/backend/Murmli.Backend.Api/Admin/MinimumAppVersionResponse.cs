namespace Murmli.Backend.Api.Admin;

public sealed record MinimumAppVersionResponse(string Platform, string? MinimumVersion, IReadOnlyList<MinimumAppVersionChangeResponse> Changes);
