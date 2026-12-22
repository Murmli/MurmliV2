using System.Diagnostics;
using System.Linq.Expressions;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Ai.Diagnostics;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Ai;
using Murmli.Backend.Data.ShoppingLists;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.DataTypes;
using Murmli.Backend.Sync.Writing;
using OpenTelemetry;

namespace Murmli.Backend.Ai.ItemRefinements;

public sealed partial class ItemRefinementRunner
{
    private const string ActionKind = "refineShoppingListItem";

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
        while (await ProcessNextAsync(cancellationToken)) { }
    }

    private async Task<bool> ProcessNextAsync(CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        ShoppingListItem? item;
        ItemRefinement? claim;
        // An idle instance polls every few seconds, without this every poll would leave traces and command logs
        using (SuppressInstrumentationScope.Begin())
        {
            var now = timeProvider.GetUtcNow();
            item = await FindInterruptedAsync(context, now, cancellationToken) ?? await FindRawAsync(context, now, cancellationToken);
            if (item is null)
            {
                return false;
            }

            claim = await ClaimAsync(context, item.Id, now, cancellationToken);
        }

        if (claim is not null)
        {
            using var activity = ActivitySource.StartActivity(ActionKind);
            activity?.SetTag(LogProperties.ScopeId, item.ScopeId.ToString()).SetTag(LogProperties.RecordId, item.Id.ToString());
            await RefineAsync(context, scope.ServiceProvider.GetRequiredService<SyncServerWriter>(), item, claim, cancellationToken);
        }

        return true;
    }

    private static Task<ShoppingListItem?> FindInterruptedAsync(MurmliDbContext context, DateTimeOffset now, CancellationToken cancellationToken) =>
        context
            .Set<ItemRefinement>()
            .Where(refinement => refinement.Articles != null && refinement.NextAttemptAt <= now)
            .Join(context.Set<ShoppingListItem>(), refinement => refinement.ItemId, item => item.Id, (_, item) => item)
            .AsNoTracking()
            .OrderBy(item => item.FreeTextArrivedAt)
            .FirstOrDefaultAsync(cancellationToken);

    private static Task<ShoppingListItem?> FindRawAsync(MurmliDbContext context, DateTimeOffset now, CancellationToken cancellationToken) =>
        context
            .Set<ShoppingListItem>()
            .AsNoTracking()
            .Where(IsRefinable(now))
            .Where(item => !context.Set<ItemRefinement>().Any(refinement => refinement.ItemId == item.Id && refinement.NextAttemptAt > now))
            .OrderBy(item => item.FreeTextArrivedAt)
            .FirstOrDefaultAsync(cancellationToken);

    // A content time after the server clock (the clock of the device is ahead) would win against the result
    private static Expression<Func<ShoppingListItem, bool>> IsRefinable(DateTimeOffset now) =>
        item => item.AiPending && !item.Checked && item.NameChangedAt <= now && item.AmountChangedAt <= now && item.CategoryChangedAt <= now;

    // One statement, so of two instances only one gets the row; a row whose result waits for its writing is due without the marker
    private static async Task<ItemRefinement?> ClaimAsync(MurmliDbContext context, Guid itemId, DateTimeOffset now, CancellationToken cancellationToken) =>
        (
            await context
                .Set<ItemRefinement>()
                .FromSql(
                    $"""
                    INSERT INTO ai.item_refinements AS claimed (item_id, account_id, checked_changed_at, next_attempt_at, failed_attempts, articles)
                    SELECT item.id, creator.id, item.checked_changed_at, {now + ClaimDuration}, 0, CASE WHEN creator.id IS NULL THEN '[]'::jsonb END
                    FROM shopping.items AS item
                    LEFT JOIN sync.member_entries AS member ON member.id = item.created_by_member_id
                    LEFT JOIN identity.users AS creator ON creator.id = member.account_id AND creator.deletion_started_at IS NULL
                    WHERE item.id = {itemId}
                    AND (item.ai_pending AND NOT item.checked OR EXISTS (SELECT FROM ai.item_refinements WHERE item_id = item.id AND articles IS NOT NULL))
                    FOR KEY SHARE OF item
                    ON CONFLICT (item_id) DO UPDATE SET
                        next_attempt_at = excluded.next_attempt_at,
                        checked_changed_at = excluded.checked_changed_at,
                        failed_attempts = CASE WHEN claimed.checked_changed_at = excluded.checked_changed_at THEN claimed.failed_attempts ELSE 0 END,
                        articles = COALESCE(claimed.articles, excluded.articles)
                    WHERE claimed.next_attempt_at <= {now}
                    RETURNING *
                    """
                )
                .AsNoTracking()
                .ToListAsync(cancellationToken)
        ).SingleOrDefault();

    private async Task RefineAsync(
        MurmliDbContext context,
        SyncServerWriter writer,
        ShoppingListItem item,
        ItemRefinement claim,
        CancellationToken cancellationToken
    )
    {
        IReadOnlyList<RefinedArticle>? articles = claim.Articles is null ? null : JsonSerializer.Deserialize<List<RefinedArticle>>(claim.Articles);
        if (articles is null)
        {
            articles = await AskAsync(context, writer, item, claim, cancellationToken);
            if (articles is null)
            {
                await RecordFailureAsync(context, item, claim, cancellationToken);
                return;
            }

            var stored = JsonSerializer.Serialize(articles);
            if (await OwnedRow(context, claim).ExecuteUpdateAsync(setters => setters.SetProperty(refinement => refinement.Articles, stored), cancellationToken) == 0)
            {
                return;
            }
        }

        if (await TryWriteAsync(writer, item, claim, articles, cancellationToken))
        {
            await OwnedRow(context, claim).ExecuteDeleteAsync(cancellationToken);
        }
        else if (articles.Count > 0)
        {
            await RecordFailureAsync(context, item, claim, cancellationToken);
        }
    }

    private Task RecordFailureAsync(MurmliDbContext context, ShoppingListItem item, ItemRefinement claim, CancellationToken cancellationToken)
    {
        LogAttemptFailed(item.ScopeId, item.Id, claim.FailedAttempts + 1);
        var now = timeProvider.GetUtcNow();
        return claim.FailedAttempts < RetryDelays.Length
            ? OwnedRow(context, claim)
                .ExecuteUpdateAsync(
                    setters =>
                        setters
                            .SetProperty(refinement => refinement.FailedAttempts, claim.FailedAttempts + 1)
                            .SetProperty(refinement => refinement.NextAttemptAt, now + RetryDelays[claim.FailedAttempts]),
                    cancellationToken
                )
            // Given up, the next round takes the marker back. An entry checked meanwhile keeps it and starts from zero once it is put back.
            : OwnedRow(context, claim)
                .Where(refinement =>
                    context
                        .Set<ShoppingListItem>()
                        .Any(entry => entry.Id == refinement.ItemId && (!entry.AiPending || !entry.Checked && entry.CheckedChangedAt == refinement.CheckedChangedAt))
                )
                .ExecuteUpdateAsync(
                    setters => setters.SetProperty(refinement => refinement.Articles, "[]").SetProperty(refinement => refinement.NextAttemptAt, now),
                    cancellationToken
                );
    }

    private async Task<IReadOnlyList<RefinedArticle>?> AskAsync(
        MurmliDbContext context,
        SyncServerWriter writer,
        ShoppingListItem item,
        ItemRefinement claim,
        CancellationToken cancellationToken
    )
    {
        IReadOnlyList<RefinedArticle>? articles;
        try
        {
            articles = await refiner.RefineAsync(item, cancellationToken);
        }
        catch (Exception exception) when (!cancellationToken.IsCancellationRequested)
        {
            // Counted like a technical failure, otherwise an entry that always throws would call the provider forever
            LogAttemptThrew(item.ScopeId, item.Id, exception.GetType().Name);
            return null;
        }

        if (articles is null or [])
        {
            return articles;
        }

        var isWritable =
            articles.Select((article, index) => CreateCommand(item, claim, article, isReplacement: index == 0)).All(writer.IsValid)
            && await context.Set<ShoppingListItem>().CountAsync(other => other.ScopeId == item.ScopeId, cancellationToken) + articles.Count - 1
                <= writer.GetMaximumRecordsPerScope(catalog.ItemDataType);
        return isWritable ? articles : [];
    }

    private async Task<bool> TryWriteAsync(
        SyncServerWriter writer,
        ShoppingListItem item,
        ItemRefinement claim,
        IReadOnlyList<RefinedArticle> articles,
        CancellationToken cancellationToken
    )
    {
        // The raw entry goes first: only its precondition shows whether the entry still waits, a create has none
        var replaced = await writer.WriteAsync(articles is [var first, ..] ? CreateCommand(item, claim, first, isReplacement: true) : CreateReset(item), cancellationToken);
        if (replaced.Status != SyncResultStatus.Applied.Key && replaced.Status != SyncResultStatus.Ignored.Key)
        {
            LogArticleNotWritten(item.ScopeId, item.Id, replaced.Status, replaced.Reason);
            return false;
        }

        var isComplete = true;
        if (replaced.Status == SyncResultStatus.Applied.Key)
        {
            foreach (var article in articles.Skip(1))
            {
                var added = await writer.WriteAsync(CreateCommand(item, claim, article, isReplacement: false), cancellationToken);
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

    private SyncServerCommand CreateCommand(ShoppingListItem item, ItemRefinement claim, RefinedArticle article, bool isReplacement)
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
            SyncActor.OnBehalfOf(claim.AccountId!.Value),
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
    private static IQueryable<ItemRefinement> OwnedRow(MurmliDbContext context, ItemRefinement claim) =>
        context.Set<ItemRefinement>().Where(refinement => refinement.ItemId == claim.ItemId && refinement.NextAttemptAt == claim.NextAttemptAt);
}
