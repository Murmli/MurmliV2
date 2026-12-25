namespace Murmli.Backend.Api.Admin;

public sealed record AdminSettingListResponse(int AppliesWithinSeconds, IReadOnlyList<AdminSettingResponse> Settings);
