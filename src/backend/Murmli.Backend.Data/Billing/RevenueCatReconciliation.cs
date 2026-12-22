namespace Murmli.Backend.Data.Billing;

public class RevenueCatReconciliation
{
    public bool Singleton { get; set; }

    public DateTimeOffset NextRunAt { get; set; }
}
