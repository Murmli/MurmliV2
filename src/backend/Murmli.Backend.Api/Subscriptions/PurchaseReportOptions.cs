using System.ComponentModel.DataAnnotations;

namespace Murmli.Backend.Api.Subscriptions;

internal sealed class PurchaseReportOptions
{
    public const string SectionName = "PurchaseReports";

    [Range(1, 1_000_000)]
    public int PerAccountPerMinute { get; set; } = 10;
}
