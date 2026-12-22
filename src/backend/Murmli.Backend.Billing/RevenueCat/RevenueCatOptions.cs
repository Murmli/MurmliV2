using System.ComponentModel.DataAnnotations;

namespace Murmli.Backend.Billing.RevenueCat;

public sealed class RevenueCatOptions
{
    public const string SectionName = "RevenueCat";

    [Required]
    public Uri? BaseAddress { get; set; } = new("https://api.revenuecat.com/v2/");

    [Required]
    public string? ApiKey { get; set; }

    [Required]
    public string? ProjectId { get; set; }

    [Required]
    [RegularExpression("(?!(?i:Bearer) ).*", ErrorMessage = "RevenueCat:WebhookAuthorization must not be a bearer token.")]
    public string? WebhookAuthorization { get; set; }

    [Required]
    public string? WebhookSigningSecret { get; set; }

    [Range(typeof(TimeSpan), "00:00:00.001", "00:01:00")]
    public TimeSpan RequestTimeout { get; set; } = TimeSpan.FromSeconds(10);

    [Range(typeof(TimeSpan), "00:01:00", "7.00:00:00")]
    public TimeSpan ReconciliationInterval { get; set; } = TimeSpan.FromHours(6);

    public bool BackgroundEnabled { get; set; } = true;
}
