namespace Murmli.Backend.Data.Apps;

public class MinimumAppVersion
{
    // The key of an AppPlatform, as text: a row of a newer version must not break reading
    public required string Platform { get; init; }

    // Null while every version is supported
    public string? Version { get; set; }
}
