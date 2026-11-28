using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;

internal sealed class TestPreference : SyncRecord
{
    public string[] Tags { get; set; } = [];

    public DateTimeOffset TagsChangedAt { get; set; }
}
