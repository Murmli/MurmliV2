namespace Murmli.Backend.Api.Admin;

public sealed record AdminSettingChangeListResponse(IReadOnlyList<AdminSettingChangeResponse> Changes);
