using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Diagnostics;

namespace Murmli.Backend.Api.Accounts;

internal sealed partial class AccountStatusService
{
    [LoggerMessage(
        EventId = LogEvents.AccountStatusInterrupted,
        EventName = nameof(LogEvents.AccountStatusInterrupted),
        Level = LogLevel.Error,
        Message = "Refreshing the account status was interrupted"
    )]
    private partial void LogAccountStatusInterrupted(Exception exception);
}
