using System.Collections.ObjectModel;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class LogRecordSignal(string eventName) : Collection<LogRecord>
{
    private volatile bool isRaised;

    public bool IsRaised => isRaised;

    // Stores nothing on purpose, so no test can read a list its host still writes to
    protected override void InsertItem(int index, LogRecord item)
    {
        if (item.EventId.Name == eventName)
        {
            isRaised = true;
        }
    }
}
