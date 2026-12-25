namespace Murmli.Backend.Api.Admin;

public sealed record AdminSettingResponse(
    string Name,
    string Kind,
    string Minimum,
    string Maximum,
    string Value,
    string? StoredValue,
    bool IsValid
);
