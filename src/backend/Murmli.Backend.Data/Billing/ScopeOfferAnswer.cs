using Thinktecture;

namespace Murmli.Backend.Data.Billing;

[SmartEnum<string>]
public partial class ScopeOfferAnswer
{
    public static readonly ScopeOfferAnswer Accepted = new("accepted");

    public static readonly ScopeOfferAnswer Declined = new("declined");
}
