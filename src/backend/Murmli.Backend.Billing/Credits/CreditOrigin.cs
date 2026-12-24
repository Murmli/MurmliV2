using Thinktecture;

namespace Murmli.Backend.Billing.Credits;

[SmartEnum<string>]
public partial class CreditOrigin
{
    public static readonly CreditOrigin Own = new("own");

    public static readonly CreditOrigin Payer = new("payer");
}
