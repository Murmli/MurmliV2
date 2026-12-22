using System.Net;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Data.Extensions;

namespace Murmli.Backend.Api.Tests.Billing;

public class CreditLedgerTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string AuthUserId = "AuthUser0000000000000000000001";

    private static readonly DateTimeOffset Start = new(2026, 1, 1, 0, 0, 0, TimeSpan.Zero);

    private static readonly DateTimeOffset ExpiryDate = Start.AddDays(10);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task GrantAsync_WithExpiryDate_AddsFullLotAndBooking()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);

        Assert.Equal(CreditBookingResult.Booked, await CreditSteps.GrantAsync(api, accountId, "grant", 30, ExpiryDate));

        Assert.Equal(30, await CreditSteps.GetBalanceAsync(api, accountId));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        var lot = Assert.Single(credits.Lots);
        Assert.Equal(
            (CreditBookingKind.Quota, 30, 30, (DateTimeOffset?)ExpiryDate, (DateTimeOffset?)null, Start),
            (lot.Kind, lot.Amount, lot.Remaining, lot.ExpiresAt, lot.ExpiredAt, lot.CreatedAt)
        );
        AssertBooking(credits, "grant", CreditBookingKind.Quota, null, 30, Start);
    }

    [Fact]
    public async Task GrantAsync_RepeatedOperation_BooksOnce()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant", 30);

        Assert.Equal(CreditBookingResult.AlreadyBooked, await CreditSteps.GrantAsync(api, accountId, "grant", 30));

        Assert.Equal(30, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Single((await CreditQueries.ReadAsync(api, accountId)).Bookings);
    }

    [Fact]
    public async Task GrantAsync_SameOperationOnOtherAccount_BooksForBothAccounts()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        var otherAccountId = await api.GetMeAsync("AuthUser0000000000000000000002");
        await CreditSteps.GrantAsync(api, accountId, "grant", 30);

        Assert.Equal(CreditBookingResult.Booked, await CreditSteps.GrantAsync(api, otherAccountId, "grant", 40));

        Assert.Equal([(30, 30)], (await CreditQueries.ReadAsync(api, accountId)).Rests);
        Assert.Equal([(40, 40)], (await CreditQueries.ReadAsync(api, otherAccountId)).Rests);
    }

    [Fact]
    public async Task GrantAsync_BesideLotBelowZero_KeepsBothRests()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10);
        await CreditSteps.DebitAsync(api, accountId, "debit", 14);

        await CreditSteps.GrantAsync(api, accountId, "grant-2", 30);

        Assert.Equal(26, await CreditSteps.GetBalanceAsync(api, accountId));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(10, -4), (30, 30)], credits.Rests);
        Assert.Equal([(30, 30)], credits.GetChanges("grant-2"));
    }

    [Theory]
    [InlineData("grant")]
    [InlineData("debit")]
    public async Task Book_SameOperationConcurrently_BooksOnce(string operation)
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "initial", 100);

        var bookedResults = await Task.WhenAll(
            Enumerable
                .Range(0, 10)
                .Select(async _ =>
                    operation == "grant"
                        ? await CreditSteps.GrantAsync(api, accountId, operation, 7) == CreditBookingResult.Booked
                        : await CreditSteps.DebitAsync(api, accountId, operation, 7) == CreditDebitResult.Booked
                )
        );

        Assert.Single(bookedResults, booked => booked);
        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal(2, credits.Bookings.Count);
        Assert.NotNull(credits.GetBooking(operation));
    }

    [Fact]
    public async Task Book_DifferentOperationsConcurrently_LosesNone()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "initial", 100);

        var debits = Task.WhenAll(Enumerable.Range(1, 10).Select(index => CreditSteps.DebitAsync(api, accountId, $"debit-{index}", 3)));
        var grants = Task.WhenAll(Enumerable.Range(1, 5).Select(index => CreditSteps.GrantAsync(api, accountId, $"grant-{index}", index)));

        Assert.All(await debits, result => Assert.Equal(CreditDebitResult.Booked, result));
        Assert.All(await grants, result => Assert.Equal(CreditBookingResult.Booked, result));
        Assert.Equal(85, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Equal(16, (await CreditQueries.ReadAsync(api, accountId)).Bookings.Count);
    }

    [Fact]
    public async Task DebitAsync_ConcurrentUntilBalanceIsUsedUp_StopsOnceBalanceIsNotAboveZero()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant", 10);

        var results = await Task.WhenAll(Enumerable.Range(1, 10).Select(index => CreditSteps.DebitAsync(api, accountId, $"debit-{index}", 3)));

        Assert.Equal(4, results.Count(result => result == CreditDebitResult.Booked));
        Assert.Equal(6, results.Count(result => result == CreditDebitResult.NotCovered));
        Assert.Equal(-2, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Equal(5, (await CreditQueries.ReadAsync(api, accountId)).Bookings.Count);
    }

    [Fact]
    public async Task DebitAsync_BalanceUsedUpExactly_NextDebitIsNotCovered()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant", 10);
        Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, accountId, "debit-1", 10));

        Assert.Equal(CreditDebitResult.NotCovered, await CreditSteps.DebitAsync(api, accountId, "debit-2", 1));

        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(10, 0)], credits.Rests);
        Assert.Equal(2, credits.Bookings.Count);
    }

    [Fact]
    public async Task DebitAsync_NotCoveredOperationRepeatedAfterGrant_Books()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        Assert.Equal(CreditDebitResult.NotCovered, await CreditSteps.DebitAsync(api, accountId, "debit", 4));
        await CreditSteps.GrantAsync(api, accountId, "grant", 10);

        Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, accountId, "debit", 4));
        Assert.Equal(CreditDebitResult.AlreadyBooked, await CreditSteps.DebitAsync(api, accountId, "debit", 4));

        Assert.Equal([(10, 6)], (await CreditQueries.ReadAsync(api, accountId)).Rests);
    }

    [Fact]
    public async Task DebitAsync_SeveralLots_TakesEarliestExpiryThenOldestAndLotsWithoutExpiryLast()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        (int Amount, DateTimeOffset? ExpiresAt)[] grants =
        [
            (11, null),
            (12, null),
            (13, ExpiryDate.AddDays(1)),
            (14, ExpiryDate.AddDays(1)),
            (15, ExpiryDate),
        ];
        foreach (var (amount, expiresAt) in grants)
        {
            await CreditSteps.GrantAsync(api, accountId, $"grant-{amount}", amount, expiresAt);
            api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        }

        foreach (var amount in new[] { 15, 13, 14, 11, 12 })
        {
            Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, accountId, $"debit-{amount}", amount));
        }

        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.All(grants, grant => Assert.Equal([(grant.Amount, -grant.Amount)], credits.GetChanges($"debit-{grant.Amount}")));
    }

    [Fact]
    public async Task DebitAsync_MoreThanFirstLotHolds_ContinuesWithNextLot()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, ExpiryDate);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 20, ExpiryDate.AddDays(1));
        await CreditSteps.GrantAsync(api, accountId, "grant-3", 30);

        Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, accountId, "debit", 25));

        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(10, 0), (20, 5), (30, 30)], credits.Rests);
        Assert.Equal([(10, -10), (20, -15)], credits.GetChanges("debit"));
        AssertBooking(credits, "debit", CreditBookingKind.Debit, null, -25, Start);
    }

    [Fact]
    public async Task DebitAsync_MoreThanAllLotsHold_BooksFullAmountAndOverdrawsLastLot()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, ExpiryDate);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 20);

        Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, accountId, "debit", 37));

        Assert.Equal(-7, await CreditSteps.GetBalanceAsync(api, accountId));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(10, 0), (20, -7)], credits.Rests);
        Assert.Equal([(10, -10), (20, -27)], credits.GetChanges("debit"));
    }

    [Fact]
    public async Task DebitAsync_LotBelowZeroExpiresFirst_SkipsIt()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, ExpiryDate);
        await CreditSteps.DebitAsync(api, accountId, "debit-1", 14);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 30);

        Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, accountId, "debit-2", 35));

        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(10, -4), (30, -5)], credits.Rests);
        Assert.Equal([(30, -35)], credits.GetChanges("debit-2"));
    }

    [Theory]
    [InlineData(14)]
    [InlineData(13)]
    public async Task DebitAsync_LotAboveZeroDoesNotOutweighLotBelowZero_IsNotCovered(int secondGrant)
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10);
        await CreditSteps.DebitAsync(api, accountId, "debit-1", 24);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", secondGrant);

        Assert.Equal(CreditDebitResult.NotCovered, await CreditSteps.DebitAsync(api, accountId, "debit-2", 1));

        Assert.Equal([(10, -14), (secondGrant, secondGrant)], (await CreditQueries.ReadAsync(api, accountId)).Rests);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(180)]
    public async Task GetOpenLotsAsync_ExpiryDateReached_IgnoresLotAndBooksItsExpiryOnce(int minutesAfterExpiry)
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 50, ExpiryDate);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 20);
        api.TimeProvider.SetUtcNow(ExpiryDate.AddMilliseconds(-1));
        Assert.Equal(70, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Equal(2, (await CreditQueries.ReadAsync(api, accountId)).Bookings.Count);
        api.TimeProvider.SetUtcNow(ExpiryDate.AddMinutes(minutesAfterExpiry));

        Assert.Equal(20, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Equal(20, await CreditSteps.GetBalanceAsync(api, accountId));

        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(20, 20), (50, 0)], credits.Rests);
        Assert.Equal(ExpiryDate, credits.GetLot(50).ExpiredAt);
        Assert.Null(credits.GetLot(20).ExpiredAt);
        Assert.Equal(3, credits.Bookings.Count);
        AssertBooking(credits, $"expiry:{credits.GetLot(50).Id}", CreditBookingKind.Expiry, CreditExpiryCause.Date, -50, ExpiryDate);
    }

    [Fact]
    public async Task GetOpenLotsAsync_LotBelowZeroExpires_RaisesBalance()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, ExpiryDate);
        await CreditSteps.DebitAsync(api, accountId, "debit-1", 25);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 5);
        Assert.Equal(-10, await CreditSteps.GetBalanceAsync(api, accountId));
        api.TimeProvider.SetUtcNow(ExpiryDate);

        Assert.Equal(5, await CreditSteps.GetBalanceAsync(api, accountId));

        var credits = await CreditQueries.ReadAsync(api, accountId);
        AssertBooking(credits, $"expiry:{credits.GetLot(10).Id}", CreditBookingKind.Expiry, CreditExpiryCause.Date, 15, ExpiryDate);
        Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, accountId, "debit-2", 1));
    }

    [Fact]
    public async Task GetOpenLotsAsync_ConcurrentAccessAfterExpiryDate_BooksExpiryOnce()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 50, ExpiryDate);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 20);
        api.TimeProvider.SetUtcNow(ExpiryDate);

        var debit = CreditSteps.DebitAsync(api, accountId, "debit", 20);
        var balances = await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => CreditSteps.GetBalanceAsync(api, accountId)));

        Assert.Equal(CreditDebitResult.Booked, await debit);
        Assert.All(balances, balance => Assert.Contains(balance, new[] { 0, 20 }));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(20, 0), (50, 0)], credits.Rests);
        Assert.Equal(4, credits.Bookings.Count);
    }

    [Fact]
    public async Task DebitAsync_OnlyExpiredLots_IsNotCoveredAndBooksTheirExpiry()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant", 10, ExpiryDate);
        api.TimeProvider.SetUtcNow(ExpiryDate);

        Assert.Equal(CreditDebitResult.NotCovered, await CreditSteps.DebitAsync(api, accountId, "debit", 1));

        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal(["expiry", "quota"], credits.Bookings.Select(booking => booking.Kind.Key));
        Assert.Equal(ExpiryDate, Assert.Single(credits.Lots).ExpiredAt);
    }

    [Fact]
    public async Task DebitAsync_EmptyLotPastExpiryDate_ExpiresItWithoutBooking()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, ExpiryDate);
        await CreditSteps.DebitAsync(api, accountId, "debit-1", 10);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 20);
        api.TimeProvider.SetUtcNow(ExpiryDate.AddHours(1));

        Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, accountId, "debit-2", 1));

        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal(ExpiryDate, credits.GetLot(10).ExpiredAt);
        Assert.DoesNotContain(credits.Bookings, booking => booking.Kind == CreditBookingKind.Expiry);
    }

    [Fact]
    public async Task GrantAsync_LotPastExpiryDate_BooksItsExpiryFirst()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, ExpiryDate);
        api.TimeProvider.SetUtcNow(ExpiryDate);

        await CreditSteps.GrantAsync(api, accountId, "grant-2", 20, ExpiryDate.AddDays(30));

        Assert.Equal([(10, 0), (20, 20)], (await CreditQueries.ReadAsync(api, accountId)).Rests);
    }

    [Fact]
    public async Task ExpireStartingCredits_BesideOtherLots_ExpiresOnlyThem()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 30, kind: CreditBookingKind.StartingCredits);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 50, ExpiryDate);
        api.TimeProvider.SetUtcNow(Start.AddDays(1));

        Assert.True(await CreditSteps.ExpireStartingCreditsAsync(api, accountId));

        Assert.Equal(50, await CreditSteps.GetBalanceAsync(api, accountId));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(30, 0), (50, 50)], credits.Rests);
        Assert.Equal(Start.AddDays(1), credits.GetLot(30).ExpiredAt);
        Assert.Null(credits.GetLot(50).ExpiredAt);
        AssertBooking(
            credits,
            CreditSteps.StartingCreditsExpiryOperationId,
            CreditBookingKind.Expiry,
            CreditExpiryCause.Subscription,
            -30,
            Start.AddDays(1)
        );
    }

    [Fact]
    public async Task ExpireStartingCredits_BelowZero_RaisesBalanceAndKeepsOtherLots()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, kind: CreditBookingKind.StartingCredits);
        await CreditSteps.DebitAsync(api, accountId, "debit", 14);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 30);

        Assert.True(await CreditSteps.ExpireStartingCreditsAsync(api, accountId));

        Assert.Equal(30, await CreditSteps.GetBalanceAsync(api, accountId));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(10, 0), (30, 30)], credits.Rests);
        Assert.Equal([(10, 4)], credits.GetChanges(CreditSteps.StartingCreditsExpiryOperationId));
        AssertBooking(credits, CreditSteps.StartingCreditsExpiryOperationId, CreditBookingKind.Expiry, CreditExpiryCause.Subscription, 4, Start);
    }

    [Fact]
    public async Task ExpireRefundedAsync_SeveralLots_BooksOneExpiryWithOneChangePerLotWithRest()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10);
        await CreditSteps.DebitAsync(api, accountId, "debit-1", 10);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 20);
        await CreditSteps.DebitAsync(api, accountId, "debit-2", 26);
        await CreditSteps.GrantAsync(api, accountId, "grant-3", 30, ExpiryDate);

        await CreditSteps.RefundAsync(api, accountId);

        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        AssertBooking(credits, CreditSteps.RefundOperationId, CreditBookingKind.Expiry, CreditExpiryCause.StoreRefund, -24, Start);
        Assert.Equal([(20, 6), (30, -30)], credits.GetChanges(CreditSteps.RefundOperationId));
        Assert.All(credits.Lots, lot => Assert.Equal(Start, lot.ExpiredAt));
    }

    [Fact]
    public async Task ExpireRefundedAsync_Concurrently_BooksOnce()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant", 10);

        await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => CreditSteps.RefundAsync(api, accountId)));

        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal(2, credits.Bookings.Count);
        Assert.Equal([(10, -10)], credits.GetChanges(CreditSteps.RefundOperationId));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ExpireStartingCredits_RepeatedAfterLaterGrant_KeepsLaterLot(bool hadLot)
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        if (hadLot)
        {
            await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, kind: CreditBookingKind.StartingCredits);
        }

        await CreditSteps.ExpireStartingCreditsAsync(api, accountId);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 40);

        await CreditSteps.ExpireStartingCreditsAsync(api, accountId);

        Assert.Equal(40, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Equal(hadLot ? 3 : 1, (await CreditQueries.ReadAsync(api, accountId)).Bookings.Count);
    }

    [Fact]
    public async Task ExpireRefundedAsync_LotPastExpiryDate_BooksItWithItsDateAndNotWithTheCause()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, ExpiryDate);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 20);
        api.TimeProvider.SetUtcNow(ExpiryDate.AddDays(1));

        await CreditSteps.RefundAsync(api, accountId);

        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(20, -20)], credits.GetChanges(CreditSteps.RefundOperationId));
        AssertBooking(credits, $"expiry:{credits.GetLot(10).Id}", CreditBookingKind.Expiry, CreditExpiryCause.Date, -10, ExpiryDate);
    }

    [Fact]
    public async Task DebitAsync_StartRefused_BooksNothing()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant", 10);

        Assert.Equal(CreditDebitResult.NotStarted, await CreditSteps.DebitAsync(api, accountId, "order", 4, isStartable: false));

        Assert.Equal([(10, 10)], (await CreditQueries.ReadAsync(api, accountId)).Rests);
        Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, accountId, "order", 4));
    }

    [Fact]
    public async Task ReverseAsync_DebitFromSeveralLots_ReturnsAmountsToTheirLots()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, ExpiryDate);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 20);
        await CreditSteps.DebitAsync(api, accountId, "order", 37);
        Assert.Equal(-7, await CreditSteps.GetBalanceAsync(api, accountId));

        Assert.Equal(CreditBookingResult.Booked, await CreditSteps.ReverseAsync(api, accountId, "order"));
        Assert.Equal(CreditBookingResult.AlreadyBooked, await CreditSteps.ReverseAsync(api, accountId, "order"));

        Assert.Equal(30, await CreditSteps.GetBalanceAsync(api, accountId));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(10, 10), (20, 20)], credits.Rests);
        Assert.Equal(4, credits.Bookings.Count);
        var debit = credits.GetBooking("order");
        var reversal = credits.GetReversal("order");
        Assert.Equal((-37, CreditActionKind.RefineShoppingListItem), (debit.Amount, debit.ActionKind));
        Assert.Equal((CreditBookingKind.Reversal, 37, CreditActionKind.RefineShoppingListItem), (reversal.Kind, reversal.Amount, reversal.ActionKind));
        Assert.Equal([(10, 10), (20, 27)], credits.GetChanges(reversal));
    }

    [Theory]
    [InlineData("dateReached", 4)]
    [InlineData("dateReached", 10)]
    [InlineData("dateReached", 14)]
    [InlineData("dateBooked", 4)]
    [InlineData("dateBooked", 10)]
    [InlineData("dateBooked", 14)]
    [InlineData("storeRefund", 4)]
    [InlineData("storeRefund", 10)]
    [InlineData("storeRefund", 14)]
    public async Task ReverseAsync_ExpiredLot_KeepsBalanceAndBooksExpiryAgain(string expiry, int amount)
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant", 10, ExpiryDate);
        await CreditSteps.DebitAsync(api, accountId, "order", amount);
        var isStoreRefund = expiry == "storeRefund";
        var expiredAt = isStoreRefund ? Start.AddDays(1) : ExpiryDate;
        api.TimeProvider.SetUtcNow(expiredAt);
        if (isStoreRefund)
        {
            await CreditSteps.RefundAsync(api, accountId);
        }
        else if (expiry == "dateBooked")
        {
            Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
        }

        api.TimeProvider.Advance(TimeSpan.FromMinutes(3));
        Assert.Equal(CreditBookingResult.Booked, await CreditSteps.ReverseAsync(api, accountId, "order"));

        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        var lot = Assert.Single(credits.Lots);
        Assert.Equal((0, (DateTimeOffset?)expiredAt), (lot.Remaining, lot.ExpiredAt));
        Assert.Equal([(10, amount)], credits.GetChanges(credits.GetReversal("order")));
        AssertBooking(
            credits,
            $"expiry:{lot.Id}:{credits.GetBooking("order").Id}",
            CreditBookingKind.Expiry,
            isStoreRefund ? CreditExpiryCause.StoreRefund : CreditExpiryCause.Date,
            -amount,
            expiredAt.AddMinutes(3)
        );
    }

    [Fact]
    public async Task ReverseAsync_OneOfSeveralLotsExpired_ReturnsOnlyTheOpenPart()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, ExpiryDate);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 20);
        await CreditSteps.DebitAsync(api, accountId, "order", 13);
        api.TimeProvider.SetUtcNow(ExpiryDate);

        await CreditSteps.ReverseAsync(api, accountId, "order");

        Assert.Equal(20, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Equal([(10, 0), (20, 20)], (await CreditQueries.ReadAsync(api, accountId)).Rests);
    }

    [Fact]
    public async Task ReverseAsync_Concurrently_BooksOnce()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant", 10);
        await CreditSteps.DebitAsync(api, accountId, "order", 7);

        var results = await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => CreditSteps.ReverseAsync(api, accountId, "order")));

        Assert.Single(results, CreditBookingResult.Booked);
        Assert.Equal(9, results.Count(result => result == CreditBookingResult.AlreadyBooked));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(10, 10)], credits.Rests);
        Assert.Equal(3, credits.Bookings.Count);
    }

    [Fact]
    public async Task Book_AccountWithoutBalanceRow_BooksFirstGrantsConcurrently()
    {
        await using var api = await StartApiAsync();
        var accountId = await GetMeWithoutBalanceRowAsync(api);
        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Equal(CreditDebitResult.NotCovered, await CreditSteps.DebitAsync(api, accountId, "debit", 1));

        var results = await Task.WhenAll(Enumerable.Range(1, 10).Select(index => CreditSteps.GrantAsync(api, accountId, $"grant-{index}", index)));

        Assert.All(results, result => Assert.Equal(CreditBookingResult.Booked, result));
        Assert.Equal(55, await CreditSteps.GetBalanceAsync(api, accountId));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal((1, 10), (credits.BalanceRowCount, credits.Lots.Count));
    }

    [Fact]
    public async Task DebitAsync_AccountWithoutBalanceRow_IsNotCoveredWithoutReadingUnlocked()
    {
        await using var api = await StartApiAsync(("Billing:LockTimeout", "00:00:00.100"), ("Database:MaxRetryDelay", "00:00:00.010"));
        var accountId = await GetMeWithoutBalanceRowAsync(api);

        // Reading on without a lock could see the lot of a concurrent first grant, the table lock makes such a read fail
        await using (await new DatabaseAdministration(connectionString).LockCreditBookingsTableAgainstReadsAsync())
        {
            Assert.Equal(CreditDebitResult.NotCovered, await CreditSteps.DebitAsync(api, accountId, "debit", 1));
        }
    }

    [Fact]
    public async Task ExecuteAsync_AccountWithoutBalanceRow_CreatesItAndKeepsLaterLots()
    {
        await using var api = await StartApiAsync();
        var accountId = await GetMeWithoutBalanceRowAsync(api);

        await CreditSteps.RefundAsync(api, accountId);
        await CreditSteps.GrantAsync(api, accountId, "grant", 10);

        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal(1, credits.BalanceRowCount);
        Assert.Equal([(10, 10)], credits.Rests);
    }

    [Fact]
    public async Task Book_UnknownAccount_ReportsItWithoutException()
    {
        await using var api = await StartApiAsync();
        var accountId = Guid.NewGuid();

        Assert.Equal(CreditBookingResult.AccountGone, await CreditSteps.GrantAsync(api, accountId, "grant", 10));
        Assert.False(await CreditSteps.ExpireStartingCreditsAsync(api, accountId));
        Assert.Equal(CreditDebitResult.NotCovered, await CreditSteps.DebitAsync(api, accountId, "debit", 10));
        Assert.Equal(CreditBookingResult.AccountGone, await CreditSteps.ReverseAsync(api, accountId, "debit"));
        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Book_AccountDeletionNotCommittedYet_WaitsAndReportsAccountGone(bool hasBalanceRow)
    {
        await using var api = await StartApiAsync();
        var accountId = await GetMeWithoutBalanceRowAsync(api);
        if (hasBalanceRow)
        {
            await CreditSteps.GrantAsync(api, accountId, "initial", 100);
        }

        var administration = new DatabaseAdministration(connectionString);
        Task<CreditBookingResult> grant;
        await using (var deletion = await administration.BeginUserDeletionAsync(accountId))
        {
            grant = CreditSteps.GrantAsync(api, accountId, "grant", 10);
            await administration.WaitForLockWaitersAsync(1);
            await deletion.CommitAsync();
        }

        Assert.Equal(CreditBookingResult.AccountGone, await grant);
        Assert.Equal(0, (await CreditQueries.ReadAsync(api, accountId)).BalanceRowCount);
    }

    [Fact]
    public async Task DebitAsync_AccountDeletionWaitsForItsLock_BooksAndDeletionRemovesEverything()
    {
        // Without retries a deadlock between the two would fail one of them
        await using var api = await StartApiAsync(("Database:MaxRetryCount", "0"));
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant", 10);
        var administration = new DatabaseAdministration(connectionString);
        Task<CreditDebitResult> debit;
        Task<HttpStatusCode> deletion;
        // The debit already holds its balance when the table lock stops its first insert
        await using (await administration.LockCreditBookingsTableAsync())
        {
            debit = CreditSteps.DebitAsync(api, accountId, "debit", 4);
            await administration.WaitForLockWaitersAsync(1);
            deletion = api.DeleteMeAsync(AuthUserId);
            await administration.WaitForLockWaitersAsync(2);
        }

        Assert.Equal(CreditDebitResult.Booked, await debit);
        Assert.Equal(HttpStatusCode.NoContent, await deletion);
        AssertEmpty(await CreditQueries.ReadAsync(api, accountId));
    }

    [Fact]
    public async Task ExecuteAsync_DeletionStartsBeforeItsEnd_HoldsTheMarkBack()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        var administration = new DatabaseAdministration(connectionString);
        Task<HttpStatusCode>? deletion = null;

        await CreditSteps.ExecuteAsync(
            api,
            accountId,
            async (_, cancellationToken) =>
            {
                deletion = api.DeleteMeAsync(AuthUserId);
                await administration.WaitForLockWaitersAsync(1);
                await using var scope = api.Services.CreateAsyncScope();
                Assert.False(
                    await scope
                        .ServiceProvider.GetRequiredService<MurmliDbContext>()
                        .Users.AnyAsync(user => user.Id == accountId && user.DeletionStartedAt != null, cancellationToken)
                );
            }
        );

        Assert.Equal(HttpStatusCode.NoContent, await deletion!);
    }

    [Fact]
    public async Task Book_LockNotFreeInTime_ReportsDisturbanceAndBooksNothing()
    {
        await using var api = await StartApiAsync(("Billing:LockTimeout", "00:00:00.100"), ("Database:MaxRetryDelay", "00:00:00.010"));
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "initial", 100);
        await using (await new DatabaseAdministration(connectionString).LockCreditBalanceAsync(accountId))
        {
            var exception = await Assert.ThrowsAnyAsync<Exception>(() => CreditSteps.DebitAsync(api, accountId, "debit", 7));

            Assert.True(exception.IsLockTimeout());
            Assert.True(exception.IsDatabaseDisturbance());
        }

        Assert.Single((await CreditQueries.ReadAsync(api, accountId)).Bookings);
        Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, accountId, "debit", 7));
    }

    [Fact]
    public async Task GrantAsync_FailedAtItsInserts_LeavesNothingForTheNextSaveOfTheContext()
    {
        await using var api = await StartApiAsync(("Billing:LockTimeout", "00:00:00.100"), ("Database:MaxRetryDelay", "00:00:00.010"));
        var accountId = await api.GetMeAsync(AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "initial", 100);
        await using var scope = api.Services.CreateAsyncScope();
        var ledger = scope.ServiceProvider.GetRequiredService<CreditLedger>();
        await using (await new DatabaseAdministration(connectionString).LockCreditBookingsTableAsync())
        {
            await Assert.ThrowsAnyAsync<Exception>(() =>
                ledger.GrantAsync(accountId, "grant", CreditBookingKind.Quota, 10, expiresAt: null, TestContext.Current.CancellationToken)
            );
        }

        await scope.ServiceProvider.GetRequiredService<MurmliDbContext>().SaveChangesAsync(TestContext.Current.CancellationToken);

        Assert.Equal([(100, 100)], (await CreditQueries.ReadAsync(api, accountId)).Rests);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(-918273645)]
    public async Task Book_AmountNotAboveZero_ThrowsWithoutNamingIt(int amount)
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);

        var grantException = await Assert.ThrowsAsync<ArgumentOutOfRangeException>(() => CreditSteps.GrantAsync(api, accountId, "grant", amount));
        var debitException = await Assert.ThrowsAsync<ArgumentOutOfRangeException>(() => CreditSteps.DebitAsync(api, accountId, "debit", amount));

        Assert.All([grantException, debitException], exception => Assert.DoesNotContain("918273645", exception.ToString()));
        Assert.Empty((await CreditQueries.ReadAsync(api, accountId)).Bookings);
    }

    [Fact]
    public async Task Book_OperationIdTooLong_Throws()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);

        Assert.Equal(CreditBookingResult.Booked, await CreditSteps.GrantAsync(api, accountId, new string('a', 200), 10));
        await Assert.ThrowsAsync<ArgumentException>(() => CreditSteps.GrantAsync(api, accountId, new string('a', 201), 10));

        Assert.Single((await CreditQueries.ReadAsync(api, accountId)).Bookings);
    }

    private Task<ApiHost> StartApiAsync(params (string Key, string Value)[] configuration)
    {
        var additionalConfiguration = configuration.ToDictionary(entry => entry.Key, string? (entry) => entry.Value);
        additionalConfiguration["Billing:Defaults"] = BillingDefaultsJson.With("""{"StartingCredits":0}""");
        return ApiHost.StartAsync(connectionString, additionalConfiguration);
    }

    private async Task<Guid> GetMeWithoutBalanceRowAsync(ApiHost api)
    {
        var accountId = await api.GetMeAsync(AuthUserId);
        await new DatabaseAdministration(connectionString).RemoveCreditBalanceAsync(accountId);
        return accountId;
    }

    private static void AssertBooking(
        StoredCredits credits,
        string operationId,
        CreditBookingKind kind,
        CreditExpiryCause? cause,
        int amount,
        DateTimeOffset bookedAt
    )
    {
        var booking = credits.GetBooking(operationId);
        Assert.Equal((kind, cause, amount, bookedAt), (booking.Kind, booking.Cause, booking.Amount, booking.BookedAt));
    }

    private static void AssertEmpty(StoredCredits credits)
    {
        Assert.Equal(0, credits.BalanceRowCount);
        Assert.Empty(credits.Lots);
        Assert.Empty(credits.Bookings);
    }
}
