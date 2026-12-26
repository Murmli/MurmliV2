namespace Murmli.Backend.Api.Admin;

public sealed record AdminSettingChangeRequest(string? Value, string? ExpectedValue);
