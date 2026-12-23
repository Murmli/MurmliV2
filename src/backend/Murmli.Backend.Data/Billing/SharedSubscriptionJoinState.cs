using Thinktecture;

namespace Murmli.Backend.Data.Billing;

[SmartEnum<string>]
public partial class SharedSubscriptionJoinState
{
    public static readonly SharedSubscriptionJoinState Waiting = new("waiting");

    public static readonly SharedSubscriptionJoinState Approved = new("approved");

    public static readonly SharedSubscriptionJoinState Declined = new("declined");

    public static readonly SharedSubscriptionJoinState Expired = new("expired");

    public static readonly SharedSubscriptionJoinState Withdrawn = new("withdrawn");
}
