using System.Collections.Concurrent;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class AccountAccessControl
{
    private readonly ConcurrentDictionary<Guid, TestAccountAccess> changed = new();

    public TestAccountAccess Get(Guid accountId) => changed.GetValueOrDefault(accountId, TestAccountAccess.Everything);

    public void Set(Guid accountId, TestAccountAccess access) => changed[accountId] = access;
}
