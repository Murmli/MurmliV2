using Thinktecture;

namespace Murmli.Backend.Data.Billing;

[SmartEnum<string>]
public partial class CreditBookingKind
{
    public static readonly CreditBookingKind StartingCredits = new("startingCredits");

    public static readonly CreditBookingKind Quota = new("quota");

    public static readonly CreditBookingKind Debit = new("debit");

    public static readonly CreditBookingKind Reversal = new("reversal");

    public static readonly CreditBookingKind Expiry = new("expiry");

    public static readonly CreditBookingKind Correction = new("correction");
}
