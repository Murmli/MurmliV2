using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Access;

public sealed record AccountSubscription(Subscription Subscription, bool IsActive);
