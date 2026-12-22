using System.ComponentModel.DataAnnotations;

namespace Murmli.Backend.Billing.Configuration;

internal sealed class BillingOptions
{
    public const string SectionName = "Billing";

    public string? Defaults { get; set; }

    [Range(typeof(TimeSpan), "00:00:01", "00:10:00")]
    public TimeSpan SettingsCacheDuration { get; set; } = TimeSpan.FromMinutes(1);

    [Range(typeof(TimeSpan), "00:00:00.001", "00:00:30")]
    public TimeSpan LockTimeout { get; set; } = TimeSpan.FromSeconds(5);
}
