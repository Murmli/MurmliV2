using Thinktecture;

namespace Murmli.Backend.Data.Billing;

[SmartEnum<string>]
public partial class CreditExpiryCause
{
    public static readonly CreditExpiryCause Date = new("date");

    public static readonly CreditExpiryCause Subscription = new("subscription");

    public static readonly CreditExpiryCause StoreRefund = new("storeRefund");
}
