namespace Murmli.Backend.Api.Admin;

public sealed record MinimumAppVersionListResponse(int AppliesWithinSeconds, IReadOnlyList<MinimumAppVersionResponse> Platforms);
