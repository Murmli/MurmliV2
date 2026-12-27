using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Ai;
using Murmli.Backend.Sync.Configuration;
using Npgsql;

namespace Murmli.Backend.Api.Admin;

internal sealed class AiModelPriceEditor(MurmliDbContext context, TimeProvider timeProvider, IOptions<SyncOptions> options)
{
    public async Task<AiModelPriceListResponse> GetAllAsync(CancellationToken cancellationToken = default)
    {
        var prices = await context.Set<AiModelPrice>().AsNoTracking().ToListAsync(cancellationToken);
        var changes = await context
            .Set<AiModelPriceChange>()
            .AsNoTracking()
            .OrderByDescending(change => change.ChangedAt)
            .ThenByDescending(change => change.Id)
            .LeftJoin(
                context.Users,
                change => change.AccountId,
                user => user.Id,
                (change, user) => new { Change = change, ChangedBy = user == null ? null : user.DisplayName }
            )
            .ToListAsync(cancellationToken);
        var answeredModels = await context.Set<AiUsage>().Select(usage => usage.Model).Distinct().ToListAsync(cancellationToken);
        var configuredModels = await context.Set<AiActionModel>().Select(entry => entry.Model).Distinct().ToListAsync(cancellationToken);
        return new AiModelPriceListResponse(
            [
                .. prices
                    .OrderBy(price => price.Model, StringComparer.Ordinal)
                    .ThenByDescending(price => price.ValidFrom)
                    .Select(price => new AiModelPriceResponse(price.Id, price.Model, GetState(price))),
            ],
            [
                .. changes.Select(entry => new AiModelPriceChangeResponse(
                    entry.Change.Model,
                    FindState(entry.Change.OldValidFrom, entry.Change.OldInputPerMillionTokens, entry.Change.OldOutputPerMillionTokens),
                    FindState(entry.Change.NewValidFrom, entry.Change.NewInputPerMillionTokens, entry.Change.NewOutputPerMillionTokens),
                    entry.Change.ChangedAt.ToUnixTimeMilliseconds(),
                    entry.ChangedBy
                )),
            ],
            [.. answeredModels.Order(StringComparer.Ordinal)],
            [.. configuredModels.Order(StringComparer.Ordinal)]
        );
    }

    public Task<AiModelPriceChangeResult> AddAsync(
        string model,
        AiModelPriceState state,
        Guid accountId,
        CancellationToken cancellationToken = default
    )
    {
        var price = new AiModelPrice
        {
            Id = Guid.NewGuid(),
            Model = model,
            ValidFrom = state.ValidFrom,
            InputPerMillionTokens = state.InputPerMillionTokens,
            OutputPerMillionTokens = state.OutputPerMillionTokens,
        };
        context.Add(price);
        return StoreAsync(price, oldState: null, state, accountId, cancellationToken);
    }

    // The expected state is the one the person saw
    public async Task<AiModelPriceChangeResult> ChangeAsync(
        Guid priceId,
        AiModelPriceState state,
        AiModelPriceState expectedState,
        Guid accountId,
        CancellationToken cancellationToken = default
    )
    {
        var price = await FindAsync(priceId, cancellationToken);
        if (price is null)
        {
            return new AiModelPriceChangeResult(AiModelPriceChangeStatus.PriceNotFound);
        }

        if (GetState(price) != expectedState)
        {
            return new AiModelPriceChangeResult(AiModelPriceChangeStatus.Conflict);
        }

        if (state == expectedState)
        {
            return new AiModelPriceChangeResult(AiModelPriceChangeStatus.Stored, new AiModelPriceResponse(price.Id, price.Model, state));
        }

        price.ValidFrom = state.ValidFrom;
        price.InputPerMillionTokens = state.InputPerMillionTokens;
        price.OutputPerMillionTokens = state.OutputPerMillionTokens;
        return await StoreAsync(price, expectedState, state, accountId, cancellationToken);
    }

    public async Task<AiModelPriceChangeResult> DeleteAsync(
        Guid priceId,
        AiModelPriceState expectedState,
        Guid accountId,
        CancellationToken cancellationToken = default
    )
    {
        var price = await FindAsync(priceId, cancellationToken);
        if (price is null)
        {
            return new AiModelPriceChangeResult(AiModelPriceChangeStatus.PriceNotFound);
        }

        if (GetState(price) != expectedState)
        {
            return new AiModelPriceChangeResult(AiModelPriceChangeStatus.Conflict);
        }

        context.Remove(price);
        return await StoreAsync(price, expectedState, newState: null, accountId, cancellationToken);
    }

    private async Task<AiModelPriceChangeResult> StoreAsync(
        AiModelPrice price,
        AiModelPriceState? oldState,
        AiModelPriceState? newState,
        Guid accountId,
        CancellationToken cancellationToken
    )
    {
        var change = new AiModelPriceChange
        {
            Id = Guid.NewGuid(),
            Model = price.Model,
            AccountId = accountId,
            ChangedAt = timeProvider.GetUtcNow(),
            OldValidFrom = oldState?.ValidFrom,
            OldInputPerMillionTokens = oldState?.InputPerMillionTokens,
            OldOutputPerMillionTokens = oldState?.OutputPerMillionTokens,
            NewValidFrom = newState?.ValidFrom,
            NewInputPerMillionTokens = newState?.InputPerMillionTokens,
            NewOutputPerMillionTokens = newState?.OutputPerMillionTokens,
        };
        context.Add(change);
        var stored = new AiModelPriceChangeResult(
            AiModelPriceChangeStatus.Stored,
            newState is null ? null : new AiModelPriceResponse(price.Id, price.Model, newState)
        );
        // The overload for a TimeSpan turns less than half a second into 0, which means no limit
        context.Database.SetCommandTimeout((int)Math.Ceiling(options.Value.LockTimeout.TotalSeconds));
        try
        {
            await context.SaveChangesAsync(cancellationToken);
            return stored;
        }
        // Another change came first, or this is the replay of a commit whose answer was lost: only then the own change exists
        catch (DbUpdateException exception)
            when (exception is DbUpdateConcurrencyException
                || exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation }
            )
        {
            context.ChangeTracker.Clear();
            if (await context.Set<AiModelPriceChange>().AnyAsync(entry => entry.Id == change.Id, cancellationToken))
            {
                return stored;
            }

            return new AiModelPriceChangeResult(
                exception is DbUpdateConcurrencyException ? AiModelPriceChangeStatus.Conflict : AiModelPriceChangeStatus.PriceExists
            );
        }
        // Only the account of the change is a foreign key here
        catch (DbUpdateException exception)
            when (exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.ForeignKeyViolation })
        {
            context.ChangeTracker.Clear();
            return new AiModelPriceChangeResult(AiModelPriceChangeStatus.AccountGone);
        }
    }

    private Task<AiModelPrice?> FindAsync(Guid priceId, CancellationToken cancellationToken) =>
        context.Set<AiModelPrice>().SingleOrDefaultAsync(price => price.Id == priceId, cancellationToken);

    private static AiModelPriceState GetState(AiModelPrice price) =>
        new(price.ValidFrom, price.InputPerMillionTokens, price.OutputPerMillionTokens);

    private static AiModelPriceState? FindState(DateOnly? validFrom, decimal? inputPerMillionTokens, decimal? outputPerMillionTokens) =>
        validFrom is { } day && inputPerMillionTokens is { } input && outputPerMillionTokens is { } output
            ? new AiModelPriceState(day, input, output)
            : null;
}
