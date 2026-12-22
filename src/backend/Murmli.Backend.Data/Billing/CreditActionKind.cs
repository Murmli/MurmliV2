using Thinktecture;

namespace Murmli.Backend.Data.Billing;

[SmartEnum<string>]
public partial class CreditActionKind
{
    public static readonly CreditActionKind RefineShoppingListItem = new("refineShoppingListItem");
}
