namespace Murmli.Backend.Api.KeyRing;

internal sealed class KeyRingOptions
{
    public const string SectionName = "DataProtection";

    public string? Certificate { get; set; }
}
