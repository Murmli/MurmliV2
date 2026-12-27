using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Api.Tests.Sync;
using Xunit.Sdk;
using Xunit.v3;

[assembly: TestCollectionOrderer<LongestTestClassFirst>]

namespace Murmli.Backend.Api.Tests.Infrastructure;

// SyncCleanupServiceTests waits a minute of real time and could otherwise run alone at the end
public sealed class LongestTestClassFirst : ITestCollectionOrderer
{
    private static readonly string LongestTestClass = CollectionAttribute.GetCollectionNameForType(typeof(SyncCleanupServiceTests));

    public IReadOnlyCollection<TTestCollection> OrderTestCollections<TTestCollection>(IReadOnlyCollection<TTestCollection> testCollections)
        where TTestCollection : ITestCollection =>
        [
            .. DefaultTestCollectionOrderer.Instance.OrderTestCollections(testCollections)
                .OrderByDescending(collection => collection.TestCollectionDisplayName == LongestTestClass),
        ];
}
