using System.Diagnostics;
using System.Linq.Expressions;
using System.Runtime.ExceptionServices;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Ai.Diagnostics;
using Murmli.Backend.Ai.Extensions;
using Murmli.Backend.Ai.Providers;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Billing.Extensions;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Ai;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Data.Extensions;
using Murmli.Backend.Data.ShoppingLists;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.DataTypes;
using Murmli.Backend.Sync.Writing;
using Npgsql;
using OpenTelemetry;

namespace Murmli.Backend.Ai.ItemRefinements;

public sealed partial class ItemRefinementRunner
{
    // Longer than the slowest answer of the provider, so only a stopped instance loses its claim
    private static readonly TimeSpan ClaimDuration = TimeSpan.FromMinutes(2);

    private static readonly TimeSpan[] RetryDelays = [TimeSpan.FromSeconds(30), TimeSpan.FromSeconds(60), TimeSpan.FromSeconds(120)];

    private static readonly ActivitySource ActivitySource = new("Murmli.Backend.Ai");

    private readonly IServiceScopeFactory scopeFactory;

    private readonly ItemRefiner refiner;

    private readonly RefinementCatalog catalog;

    private readonly TimeProvider timeProvider;

    private readonly ILogger<ItemRefinementRunner> logger;

    internal ItemRefinementRunner(
        IServiceScopeFactory scopeFactory,
        ItemRefiner refiner,
        RefinementCatalog catalog,
        TimeProvider timeProvider,
        ILogger<ItemRefinementRunner> logger
    )
    {
        this.scopeFactory = scopeFactory;
        this.refiner = refiner;
        this.catalog = catalog;
        this.timeProvider = timeProvider;
        this.logger = logger;
    }

    public async Task RunAsync(CancellationToken cancellationToken = default)
    {
        var failedPayers = new Dictionary<Guid, Exception>();
        while (await ResumeNextAsync(failedPayers, cancellationToken) || await StartNextAsync(failedPayers, cancellationToken)) { }

        if (failedPayers.Count > 0)
        {
            ExceptionDispatchInfo.Throw(failedPayers.Values.First());
        }
    }

    private async Task<bool> ResumeNextAsync(Dictionary<Guid, Exception> failedPayers, CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        ItemRefinement? refinement;
        // An idle instance polls every few seconds, without this every poll would leave traces and command logs
        using (SuppressInstrumentationScope.Begin())
        {
            refinement = await ClaimDueAsync(context, [.. failedPayers.Keys], timeProvider.GetUtcNow(), cancellationToken);
        }

        if (refinement is null)
        {
            return false;
        }

        // One statement with the claim: once it is lost, the entry may already hold the result of another worker and would look changed by hand
        var claimed = await OwnedRow(context, refinement)
            .Select(row => new
            {
                Item = context.Set<ShoppingListItem>().SingleOrDefault(item => item.Id == row.ItemId),
                IsCreatorActive = context.Users.Any(user => user.Id == row.AccountId && user.DeletionStartedAt == null),
                // Who has paid, not who pays for the creator now
                PayerId = context
                    .Set<CreditBooking>()
                    .Where(debit => debit.Id == row.OrderId)
                    .Select(debit => (Guid?)debit.AccountId)
                    .SingleOrDefault(),
            })
            .AsNoTracking()
            .SingleOrDefaultAsync(cancellationToken);
        if (claimed is null)
        {
            return true;
        }

        try
        {
            await ResumeAsync(scope.ServiceProvider, claimed.Item, refinement, claimed.IsCreatorActive, cancellationToken);
        }
        catch (Exception exception) when (claimed.PayerId is not null && !cancellationToken.IsCancellationRequested)
        {
            // Several due orders of one payer would otherwise end every round before an entry of any other payer starts
            failedPayers.Add(claimed.PayerId.Value, exception);
        }

        return true;
    }

    private async Task ResumeAsync(
        IServiceProvider services,
        ShoppingListItem? item,
        ItemRefinement refinement,
        bool isCreatorActive,
        CancellationToken cancellationToken
    )
    {
        if (refinement.Articles is null && !IsUnchanged(item, refinement))
        {
            await services.GetRequiredService<CreditLedger>().ReverseAsync(refinement.OrderId, cancellationToken);
            await OwnedRow(services.GetRequiredService<MurmliDbContext>(), refinement).ExecuteDeleteAsync(cancellationToken);
            return;
        }

        await RefineAsync(services, item, refinement, isCreatorActive, cancellationToken);
    }

    private async Task<bool> StartNextAsync(Dictionary<Guid, Exception> failedPayers, CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        var now = timeProvider.GetUtcNow();
        RawEntry? raw;
        using (SuppressInstrumentationScope.Begin())
        {
            raw =
                await FindExcludedAsync(context, cancellationToken)
                ?? await FindRawAsync(context, scope.ServiceProvider.GetRequiredService<CreditLedger>(), failedPayers.Keys, now, cancellationToken);
        }

        if (raw is null)
        {
            return false;
        }

        var refinement = new ItemRefinement
        {
            ItemId = raw.Item.Id,
            OrderId = Guid.NewGuid(),
            AccountId = raw.CreatorId,
            CheckedChangedAt = raw.Item.CheckedChangedAt,
            NextAttemptAt = now + ClaimDuration,
            FailedAttempts = 0,
        };
        bool isStarted;
        try
        {
            isStarted = await TryStartAsync(scope.ServiceProvider, refinement, cancellationToken);
        }
        catch (Exception exception) when (raw.PayerId is not null && !cancellationToken.IsCancellationRequested)
        {
            // A failed start leaves no trace, so its entry would stay the oldest one and hold up those of all other payers
            failedPayers.Add(raw.PayerId.Value, exception);
            return true;
        }

        if (isStarted)
        {
            await RefineAsync(scope.ServiceProvider, raw.Item, refinement, isCreatorActive: raw.CreatorId is not null, cancellationToken);
        }

        return true;
    }

    private static async Task<ItemRefinement?> ClaimDueAsync(
        MurmliDbContext context,
        Guid[] skippedPayerIds,
        DateTimeOffset now,
        CancellationToken cancellationToken
    ) =>
        (
            await context
                .Set<ItemRefinement>()
                .FromSql(
                    $"""
                    UPDATE ai.item_refinements SET next_attempt_at = {now + ClaimDuration}
                    WHERE item_id = (
                        SELECT item_id FROM ai.item_refinements AS refinement
                        WHERE next_attempt_at <= {now} AND NOT EXISTS (
                            SELECT 1 FROM billing.bookings AS debit
                            WHERE debit.id = refinement.order_id AND debit.account_id = ANY({skippedPayerIds})
                        )
                        ORDER BY next_attempt_at
                        LIMIT 1
                        FOR UPDATE SKIP LOCKED
                    )
                    RETURNING *
                    """
                )
                .AsNoTracking()
                .ToListAsync(cancellationToken)
        ).SingleOrDefault();

    // Without a creator nobody orders the entry, it only stops waiting: checked or not, covered or not
    private static Task<RawEntry?> FindExcludedAsync(MurmliDbContext context, CancellationToken cancellationToken) =>
        context
            .Users.Where(user => user.AiExcludedUntil != null)
            .Join(
                context.Set<SyncMemberEntry>(),
                user => user.Id,
                member => member.AccountId,
                (user, member) =>
                    new
                    {
                        MemberId = member.Id,
                        IsExcluded = user.IsAiLocked || user.IsLocked,
                        user.AiExcludedUntil,
                    }
            )
            .Join(
                context.Set<ShoppingListItem>().Where(item => item.AiPending),
                creator => creator.MemberId,
                item => item.CreatedByMemberId,
                (creator, item) => new { Creator = creator, Item = item }
            )
            .Where(entry => entry.Creator.IsExcluded || entry.Item.FreeTextArrivedAt <= entry.Creator.AiExcludedUntil)
            .Where(entry => !context.Set<ItemRefinement>().Any(refinement => refinement.ItemId == entry.Item.Id))
            .OrderBy(entry => entry.Item.FreeTextArrivedAt)
            .Select(entry => new RawEntry(entry.Item, null, null))
            .AsNoTracking()
            .FirstOrDefaultAsync(cancellationToken);

    // The search and the start ask the same: an entry that is found but never started would be found again at once, forever
    private static IQueryable<ShoppingListItem> GetOrderableItems(MurmliDbContext context) =>
        context
            .GetAccountsWithAi()
            .Join(
                context.Set<SyncMemberEntry>(),
                user => user.Id,
                member => member.AccountId,
                (user, member) => new { MemberId = member.Id, user.AiExcludedUntil }
            )
            .Join(
                context.Set<ShoppingListItem>(),
                creator => creator.MemberId,
                item => item.CreatedByMemberId,
                (creator, item) => new { creator.AiExcludedUntil, Item = item }
            )
            .Where(entry => entry.AiExcludedUntil == null || entry.Item.FreeTextArrivedAt > entry.AiExcludedUntil)
            .Select(entry => entry.Item);

    private static Task<RawEntry?> FindRawAsync(
        MurmliDbContext context,
        CreditLedger ledger,
        IReadOnlyCollection<Guid> skippedPayerIds,
        DateTimeOffset now,
        CancellationToken cancellationToken
    )
    {
        var coveredAccountIds = ledger.GetCoveredAccountIds();
        var orderableItems = GetOrderableItems(context);
        // The creator orders an entry. The debit decides again who pays, under its locks
        var creators = context
            .Set<SyncMemberEntry>()
            .Join(
                context.Users.Where(user => user.DeletionStartedAt == null),
                member => member.AccountId,
                user => user.Id,
                (member, user) => new { MemberId = member.Id, AccountId = user.Id }
            )
            .LeftJoin(
                context.GetCreditPayers(),
                creator => creator.AccountId,
                payer => payer.AccountId,
                (creator, payer) =>
                    new
                    {
                        creator.MemberId,
                        creator.AccountId,
                        PayerId = (Guid?)payer!.PayerAccountId ?? creator.AccountId,
                    }
            );
        return context
            .Set<ShoppingListItem>()
            .AsNoTracking()
            .Where(IsRefinable(now))
            .Where(item => !context.Set<ItemRefinement>().Any(refinement => refinement.ItemId == item.Id))
            .LeftJoin(
                creators,
                item => item.CreatedByMemberId,
                creator => creator.MemberId,
                (item, creator) =>
                    new
                    {
                        Item = item,
                        CreatorId = (Guid?)creator!.AccountId,
                        PayerId = (Guid?)creator.PayerId,
                    }
            )
            .Where(entry =>
                entry.PayerId == null
                // Contains would sum the lots of all accounts in every search
                || (
                    coveredAccountIds.Any(accountId => accountId == entry.PayerId)
                    && !skippedPayerIds.Contains(entry.PayerId.Value)
                    && orderableItems.Any(item => item.Id == entry.Item.Id)
                )
            )
            .OrderBy(entry => entry.Item.FreeTextArrivedAt)
            .Select(entry => new RawEntry(entry.Item, entry.CreatorId, entry.PayerId))
            .FirstOrDefaultAsync(cancellationToken);
    }

    private static async Task<bool> TryStartAsync(IServiceProvider services, ItemRefinement refinement, CancellationToken cancellationToken)
    {
        var context = services.GetRequiredService<MurmliDbContext>();
        if (refinement.AccountId is not { } creatorId)
        {
            return await TryAddRowAsync(context, refinement, cancellationToken);
        }

        var price = await services
            .GetRequiredService<BillingSettingsReader>()
            .GetAsync(BillingSettings.ActionPrices[CreditActionKind.RefineShoppingListItem], cancellationToken);
        var result = await services
            .GetRequiredService<CreditLedger>()
            .DebitAsync(
                creatorId,
                refinement.OrderId,
                CreditActionKind.RefineShoppingListItem,
                price,
                async startCancellationToken =>
                    await GetOrderableItems(context).AnyAsync(item => item.Id == refinement.ItemId, startCancellationToken)
                    && await TryAddRowAsync(context, refinement, startCancellationToken),
                cancellationToken
            );
        return result is CreditDebitResult.Booked or CreditDebitResult.AlreadyBooked;
    }

    // Adds nothing when another worker was faster or the entry was changed, checked or deleted since the lookup.
    // Without an account the row only ends the waiting, for a checked entry as well
    private static async Task<bool> TryAddRowAsync(MurmliDbContext context, ItemRefinement refinement, CancellationToken cancellationToken) =>
        await context.Database.ExecuteSqlAsync(
            $"""
            INSERT INTO ai.item_refinements (item_id, order_id, account_id, checked_changed_at, next_attempt_at, failed_attempts)
            SELECT id, {refinement.OrderId}, {refinement.AccountId}, checked_changed_at, {refinement.NextAttemptAt}, 0
            FROM shopping.items
            WHERE id = {refinement.ItemId} AND ai_pending AND (NOT checked OR {refinement.AccountId is null})
            ON CONFLICT (item_id) DO NOTHING
            """,
            cancellationToken
        ) == 1;

    private static bool IsUnchanged(ShoppingListItem? item, ItemRefinement refinement) =>
        item is { AiPending: true, Checked: false } && item.CheckedChangedAt == refinement.CheckedChangedAt;

    // A content time after the server clock (the clock of the device is ahead) would win against the result
    private static Expression<Func<ShoppingListItem, bool>> IsRefinable(DateTimeOffset now) =>
        item => item.AiPending && !item.Checked && item.NameChangedAt <= now && item.AmountChangedAt <= now && item.CategoryChangedAt <= now;

    private async Task RefineAsync(
        IServiceProvider services,
        ShoppingListItem? item,
        ItemRefinement refinement,
        bool isCreatorActive,
        CancellationToken cancellationToken
    )
    {
        var context = services.GetRequiredService<MurmliDbContext>();
        var writer = services.GetRequiredService<SyncServerWriter>();
        using var activity = ActivitySource.StartActivity(CreditActionKind.RefineShoppingListItem.Key);
        activity?.SetTag(LogProperties.ScopeId, item?.ScopeId.ToString()).SetTag(LogProperties.RecordId, refinement.ItemId.ToString());
        IReadOnlyList<RefinedArticle>? articles = refinement.Articles is null ? null : JsonSerializer.Deserialize<List<RefinedArticle>>(refinement.Articles);
        if (refinement.FailedAttempts > RetryDelays.Length || refinement.AccountId is null || (articles is null && !isCreatorActive))
        {
            articles = [];
        }

        if (articles is null)
        {
            articles = await AskAsync(context, writer, item!, refinement, cancellationToken);
            if (articles is null)
            {
                await RecordFailureAsync(context, item!, refinement, cancellationToken);
                return;
            }

            var stored = JsonSerializer.Serialize(articles);
            if (await OwnedRow(context, refinement).ExecuteUpdateAsync(setters => setters.SetProperty(row => row.Articles, stored), cancellationToken) == 0)
            {
                return;
            }
        }

        if (articles is [])
        {
            await services.GetRequiredService<CreditLedger>().ReverseAsync(refinement.OrderId, cancellationToken);
        }

        if (item is null || await TryWriteAsync(writer, item, refinement, articles, cancellationToken))
        {
            await OwnedRow(context, refinement).ExecuteDeleteAsync(cancellationToken);
        }
        else if (articles.Count > 0)
        {
            await RecordFailureAsync(context, item, refinement, cancellationToken);
        }
    }

    // After the last failure the row is due at once, and the next round gives the order up
    private Task RecordFailureAsync(MurmliDbContext context, ShoppingListItem item, ItemRefinement refinement, CancellationToken cancellationToken)
    {
        LogAttemptFailed(item.ScopeId, item.Id, refinement.FailedAttempts + 1);
        var nextAttemptAt = timeProvider.GetUtcNow() + RetryDelays.ElementAtOrDefault(refinement.FailedAttempts);
        return OwnedRow(context, refinement)
            .ExecuteUpdateAsync(
                setters =>
                    setters
                        .SetProperty(row => row.FailedAttempts, refinement.FailedAttempts + 1)
                        .SetProperty(row => row.NextAttemptAt, nextAttemptAt),
                cancellationToken
            );
    }

    private async Task<IReadOnlyList<RefinedArticle>?> AskAsync(
        MurmliDbContext context,
        SyncServerWriter writer,
        ShoppingListItem item,
        ItemRefinement refinement,
        CancellationToken cancellationToken
    )
    {
        IReadOnlyList<RefinedArticle>? articles;
        TokenUsage? usage;
        try
        {
            (articles, usage) = await refiner.RefineAsync(item, cancellationToken);
        }
        // A disturbance while the keys and models are read ends the round like any other of the database, before the provider was called
        catch (Exception exception) when (!cancellationToken.IsCancellationRequested && !exception.IsDatabaseDisturbance())
        {
            // Counted like a technical failure, otherwise an entry that always throws would call the provider forever
            LogAttemptThrew(item.ScopeId, item.Id, exception.GetType().Name);
            return null;
        }

        if (usage is not null)
        {
            context.Add(
                new AiUsage
                {
                    Id = Guid.NewGuid(),
                    OrderId = refinement.OrderId,
                    ActionKind = CreditActionKind.RefineShoppingListItem,
                    Model = usage.Model,
                    InputTokens = usage.InputTokens,
                    OutputTokens = usage.OutputTokens,
                    AnsweredAt = timeProvider.GetUtcNow(),
                }
            );
            try
            {
                // The provider has already charged for the answer, so a shutdown at this moment must not lose it
                await context.SaveChangesAsync(CancellationToken.None);
            }
            catch (DbUpdateException exception) when (exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
            {
                // Only a replay after an ambiguous commit meets the new id again, so the row is stored
                context.ChangeTracker.Clear();
            }
        }

        if (articles is null or [])
        {
            return articles;
        }

        var isWritable =
            articles.Select((article, index) => CreateCommand(item, refinement, article, isReplacement: index == 0)).All(writer.IsValid)
            && await context.Set<ShoppingListItem>().CountAsync(other => other.ScopeId == item.ScopeId, cancellationToken) + articles.Count - 1
                <= writer.GetMaximumRecordsPerScope(catalog.ItemDataType);
        return isWritable ? articles : [];
    }

    private async Task<bool> TryWriteAsync(
        SyncServerWriter writer,
        ShoppingListItem item,
        ItemRefinement refinement,
        IReadOnlyList<RefinedArticle> articles,
        CancellationToken cancellationToken
    )
    {
        // The raw entry goes first: only its precondition shows whether the entry still waits, a create has none
        var replaced = await writer.WriteAsync(articles is [var first, ..] ? CreateCommand(item, refinement, first, isReplacement: true) : CreateReset(item), cancellationToken);
        // Without its list the entry is as gone as a deleted one, which is ignored
        if (
            replaced.Status != SyncResultStatus.Applied.Key
            && replaced.Status != SyncResultStatus.Ignored.Key
            && replaced.Reason != SyncRejectionReason.NoAccess.Key
        )
        {
            LogArticleNotWritten(item.ScopeId, item.Id, replaced.Status, replaced.Reason);
            return false;
        }

        var isComplete = true;
        if (replaced.Status == SyncResultStatus.Applied.Key)
        {
            foreach (var article in articles.Skip(1))
            {
                var added = await writer.WriteAsync(CreateCommand(item, refinement, article, isReplacement: false), cancellationToken);
                if (added.Status != SyncResultStatus.Applied.Key)
                {
                    LogArticleNotWritten(item.ScopeId, item.Id, added.Status, added.Reason ?? added.Cause);
                    isComplete &= added.Status != SyncResultStatus.Failed.Key;
                }
            }
        }

        if (isComplete)
        {
            LogCompleted(item.ScopeId, item.Id, articles.Count, replaced.Status);
        }

        return isComplete;
    }

    private SyncServerCommand CreateCommand(ShoppingListItem item, ItemRefinement refinement, RefinedArticle article, bool isReplacement)
    {
        var fields = new Dictionary<string, JsonElement>
        {
            ["name"] = JsonSerializer.SerializeToElement(article.Name),
            ["quantity"] = JsonSerializer.SerializeToElement(article.Quantity),
            ["unit"] = JsonSerializer.SerializeToElement(article.Unit),
            ["category"] = JsonSerializer.SerializeToElement(article.Category),
        };
        if (isReplacement)
        {
            fields.Add("aiPending", JsonSerializer.SerializeToElement(false));
        }
        else
        {
            fields.Add("language", JsonSerializer.SerializeToElement(item.Language));
        }

        return new SyncServerCommand(
            article.CommandId,
            SyncActor.OnBehalfOf(refinement.AccountId!.Value),
            isReplacement ? SyncCommandKind.SetFields : SyncCommandKind.Create,
            item.ScopeId,
            catalog.ItemDataType,
            isReplacement ? item.Id : Guid.NewGuid(),
            fields,
            isReplacement ? IsStillRefinable() : null
        );
    }

    private SyncServerCommand CreateReset(ShoppingListItem item) =>
        new(
            Guid.NewGuid(),
            SyncActor.System,
            SyncCommandKind.SetFields,
            item.ScopeId,
            catalog.ItemDataType,
            item.Id,
            new Dictionary<string, JsonElement> { ["aiPending"] = JsonSerializer.SerializeToElement(false) },
            record => ((ShoppingListItem)record).AiPending
        );

    private Func<SyncRecord, bool> IsStillRefinable()
    {
        var isRefinable = IsRefinable(timeProvider.GetUtcNow()).Compile();
        return record => isRefinable((ShoppingListItem)record);
    }

    // The end of the claim identifies it: every later claim ends later, so a worker that lost its claim changes nothing
    private static IQueryable<ItemRefinement> OwnedRow(MurmliDbContext context, ItemRefinement refinement) =>
        context.Set<ItemRefinement>().Where(row => row.ItemId == refinement.ItemId && row.NextAttemptAt == refinement.NextAttemptAt);

    private sealed record RawEntry(ShoppingListItem Item, Guid? CreatorId, Guid? PayerId);
}
