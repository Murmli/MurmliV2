using System.Text.Json.Serialization;

namespace Murmli.Backend.Api.Admin;

// Null stands for no minimum version, so a body without one of the two versions must not pass for it
public sealed record MinimumAppVersionChangeRequest(
    [property: JsonRequired] string? MinimumVersion,
    [property: JsonRequired] string? ExpectedMinimumVersion,
    string? Reason
);
