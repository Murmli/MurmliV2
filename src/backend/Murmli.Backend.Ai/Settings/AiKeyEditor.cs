using System.Diagnostics;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Murmli.Backend.Ai.Providers;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Ai;
using Murmli.Backend.Sync.Configuration;
using Npgsql;

namespace Murmli.Backend.Ai.Settings;

// Works on the tables instead of the keys AiSettingsReader holds, which may be older than a change just made
public sealed class AiKeyEditor
{
    private readonly MurmliDbContext context;

    private readonly IAiProvider provider;

    private readonly AiKeyProtector keyProtector;

    private readonly TimeProvider timeProvider;

    private readonly IOptions<SyncOptions> options;

    internal AiKeyEditor(
        MurmliDbContext context,
        IAiProvider provider,
        AiKeyProtector keyProtector,
        TimeProvider timeProvider,
        IOptions<SyncOptions> options
    )
    {
        this.context = context;
        this.provider = provider;
        this.keyProtector = keyProtector;
        this.timeProvider = timeProvider;
        this.options = options;
    }

    // A call that started with the old keys just before every instance reads them again still runs to its end
    public static TimeSpan AppliesWithin => AiSettingsReader.CacheDuration + AnthropicProvider.AttemptTimeout;

    public async Task<AiKeyOverview> GetAllAsync(CancellationToken cancellationToken = default)
    {
        var keys = await context.Set<AiProviderKey>().AsNoTracking().ToListAsync(cancellationToken);
        var changes = await context
            .Set<AiProviderKeyChange>()
            .OrderByDescending(change => change.ChangedAt)
            .ThenByDescending(change => change.Id)
            .LeftJoin(
                context.Users,
                change => change.AccountId,
                user => user.Id,
                (change, user) =>
                    new AiKeyChangeInfo(
                        change.Provider,
                        change.Name,
                        change.LastCharacters,
                        change.OldPosition,
                        change.NewPosition,
                        change.ChangedAt,
                        user == null ? null : user.DisplayName
                    )
            )
            .ToListAsync(cancellationToken);
        return new AiKeyOverview(
            [
                .. keys.OrderBy(key => key.Provider, StringComparer.Ordinal)
                    .ThenBy(key => key.Position)
                    .Select(key => Describe(key, keyProtector.TryUnprotect(key.ProtectedKey, out _))),
            ],
            changes
        );
    }

    // The expected ids are all keys of the provider in the order the person saw
    public async Task<AiKeyChangeResult> AddAsync(
        string keyProvider,
        string name,
        string apiKey,
        IReadOnlyList<Guid> expectedKeyIds,
        Guid accountId,
        CancellationToken cancellationToken = default
    )
    {
        var (list, keys) = await LoadAsync(keyProvider, cancellationToken);
        if (!IsExpected(keys, expectedKeyIds))
        {
            return new AiKeyChangeResult(AiKeyChangeStatus.Conflict);
        }

        var test = await provider.TestKeyAsync(apiKey, cancellationToken);
        switch (test.Status)
        {
            case AiTestStatus.Accepted:
                break;
            case AiTestStatus.Rejected:
                return new AiKeyChangeResult(AiKeyChangeStatus.NotAccepted, Reason: test.Reason);
            case AiTestStatus.Unavailable:
                return new AiKeyChangeResult(AiKeyChangeStatus.ProviderUnavailable);
            default:
                throw new UnreachableException();
        }

        var key = new AiProviderKey
        {
            Id = Guid.NewGuid(),
            Provider = keyProvider,
            Name = name,
            ProtectedKey = keyProtector.Protect(apiKey),
            LastCharacters = AiKeyFormat.GetLastCharacters(apiKey),
            Position = keys.Count + 1,
        };
        context.Add(key);
        var status = await StoreAsync(list, key, oldPosition: null, newPosition: key.Position, accountId, cancellationToken);
        return new AiKeyChangeResult(status, status == AiKeyChangeStatus.Stored ? Describe(key, isReadable: true) : null);
    }

    public async Task<AiKeyChangeResult> MoveAsync(
        Guid keyId,
        int position,
        IReadOnlyList<Guid> expectedKeyIds,
        Guid accountId,
        CancellationToken cancellationToken = default
    )
    {
        if (await FindAsync(keyId, expectedKeyIds, cancellationToken) is not var (list, keys, key))
        {
            return new AiKeyChangeResult(AiKeyChangeStatus.Conflict);
        }

        var oldPosition = key.Position;
        if (oldPosition == position)
        {
            return new AiKeyChangeResult(AiKeyChangeStatus.Stored);
        }

        keys.Remove(key);
        keys.Insert(position - 1, key);
        Renumber(keys);
        return new AiKeyChangeResult(await StoreAsync(list, key, oldPosition, position, accountId, cancellationToken));
    }

    public async Task<AiKeyChangeResult> RemoveAsync(
        Guid keyId,
        IReadOnlyList<Guid> expectedKeyIds,
        Guid accountId,
        CancellationToken cancellationToken = default
    )
    {
        if (await FindAsync(keyId, expectedKeyIds, cancellationToken) is not var (list, keys, key))
        {
            return new AiKeyChangeResult(AiKeyChangeStatus.Conflict);
        }

        context.Remove(key);
        keys.Remove(key);
        Renumber(keys);
        return new AiKeyChangeResult(
            await StoreAsync(list, key, oldPosition: key.Position, newPosition: null, accountId, cancellationToken)
        );
    }

    // Null if the person saw other keys than the stored ones
    private async Task<(AiProviderKeyList? List, List<AiProviderKey> Keys, AiProviderKey Key)?> FindAsync(
        Guid keyId,
        IReadOnlyList<Guid> expectedKeyIds,
        CancellationToken cancellationToken
    )
    {
        var keyProvider = await context
            .Set<AiProviderKey>()
            .Where(key => key.Id == keyId)
            .Select(key => key.Provider)
            .SingleOrDefaultAsync(cancellationToken);
        if (keyProvider is null)
        {
            return null;
        }

        var (list, keys) = await LoadAsync(keyProvider, cancellationToken);
        return IsExpected(keys, expectedKeyIds) && keys.Find(key => key.Id == keyId) is { } found ? (list, keys, found) : null;
    }

    private async Task<(AiProviderKeyList? List, List<AiProviderKey> Keys)> LoadAsync(string keyProvider, CancellationToken cancellationToken)
    {
        // The list first: a change between both queries then makes saving fail, the other way round it would stay unnoticed
        var list = await context.Set<AiProviderKeyList>().SingleOrDefaultAsync(entry => entry.Provider == keyProvider, cancellationToken);
        var keys = await context
            .Set<AiProviderKey>()
            .Where(key => key.Provider == keyProvider)
            .OrderBy(key => key.Position)
            .ToListAsync(cancellationToken);
        return (list, keys);
    }

    private async Task<AiKeyChangeStatus> StoreAsync(
        AiProviderKeyList? list,
        AiProviderKey key,
        int? oldPosition,
        int? newPosition,
        Guid accountId,
        CancellationToken cancellationToken
    )
    {
        if (list is null)
        {
            context.Add(new AiProviderKeyList { Provider = key.Provider, Version = 1 });
        }
        else
        {
            list.Version++;
        }

        var change = new AiProviderKeyChange
        {
            Id = Guid.NewGuid(),
            Provider = key.Provider,
            Name = key.Name,
            LastCharacters = key.LastCharacters,
            AccountId = accountId,
            ChangedAt = timeProvider.GetUtcNow(),
            OldPosition = oldPosition,
            NewPosition = newPosition,
        };
        context.Add(change);
        // The overload for a TimeSpan turns less than half a second into 0, which means no limit
        context.Database.SetCommandTimeout((int)Math.Ceiling(options.Value.LockTimeout.TotalSeconds));
        try
        {
            await context.SaveChangesAsync(cancellationToken);
            return AiKeyChangeStatus.Stored;
        }
        // Another change came first, or this is the replay of a commit whose answer was lost: only then the own change exists
        catch (DbUpdateException exception)
            when (exception is DbUpdateConcurrencyException
                || exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation }
            )
        {
            context.ChangeTracker.Clear();
            return await context.Set<AiProviderKeyChange>().AnyAsync(entry => entry.Id == change.Id, cancellationToken)
                ? AiKeyChangeStatus.Stored
                : AiKeyChangeStatus.Conflict;
        }
        // Only the account of the change is a foreign key here
        catch (DbUpdateException exception)
            when (exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.ForeignKeyViolation })
        {
            context.ChangeTracker.Clear();
            return AiKeyChangeStatus.AccountGone;
        }
    }

    private static bool IsExpected(List<AiProviderKey> keys, IReadOnlyList<Guid> expectedKeyIds) =>
        keys.Select(key => key.Id).SequenceEqual(expectedKeyIds);

    private static void Renumber(List<AiProviderKey> keys)
    {
        foreach (var (index, key) in keys.Index())
        {
            key.Position = index + 1;
        }
    }

    private static AiKeyInfo Describe(AiProviderKey key, bool isReadable) =>
        new(key.Id, key.Provider, key.Name, key.LastCharacters, isReadable);
}
