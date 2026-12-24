using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Diagnostics;

namespace Murmli.Backend.Api.ShoppingLists;

internal sealed partial class ItemRefinementService
{
    [LoggerMessage(
        EventId = LogEvents.ItemRefinementInterrupted,
        EventName = nameof(LogEvents.ItemRefinementInterrupted),
        Level = LogLevel.Error,
        Message = "Refining shopping list items was interrupted"
    )]
    private partial void LogItemRefinementInterrupted(Exception exception);
}
