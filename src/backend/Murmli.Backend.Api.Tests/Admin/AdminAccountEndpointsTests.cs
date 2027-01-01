using System.Net;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Billing.Credits;

namespace Murmli.Backend.Api.Tests.Admin;

public class AdminAccountEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const int StartingCredits = 30;

    private static readonly DateTimeOffset Start = ApiHost.ClockStart;

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Theory]
    [InlineData("%", "100% Anna", "100 Anna")]
    [InlineData("0% a", "100% Anna", "1000 Anna")]
    [InlineData("a_b", "Xa_bX", "Xa-bX")]
    [InlineData("\\", "back\\slash", "backslash")]
    [InlineData("JÜRG", "Jürgen", "Jurgen")]
    [InlineData("ju\u0308rg", "Jürgen", "Jurgen")]
    [InlineData("  anna maria ", "Eva Anna Maria", "Eva Annamaria")]
    public async Task SearchAccounts_PartOfAName_FindsOnlyNamesThatContainItLiterally(string term, string matchingName, string otherName)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var match = await AdminAccountSteps.SignInAsync(api, matchingName);
        await AdminAccountSteps.SignInAsync(api, otherName);

        var result = await admin.FindAccountsAsync(term);

        Assert.Equal([(match.AccountId, matchingName)], result.Accounts.Select(account => (account.AccountId, account.DisplayName)));
        Assert.False(result.HasMore);
    }

    [Theory]
    [InlineData("D")]
    [InlineData("N")]
    [InlineData("B")]
    public async Task SearchAccounts_AccountId_FindsAccountEvenWithoutDisplayName(string format)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await Administration.ClearDisplayNameAsync(device.AccountId);

        var result = await admin.FindAccountsAsync($" {device.AccountId.ToString(format).ToUpperInvariant()} ");

        Assert.Equal(CreateResponse(device.AccountId, displayName: null), Assert.Single(result.Accounts));
        Assert.False(result.HasMore);
    }

    [Fact]
    public async Task SearchAccounts_OneHit_ReturnsNothingElseAboutTheAccount()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        var device = await AdminAccountSteps.SignInAsync(api, "Anna");

        using var response = await admin.SearchAccountsAsync("anna");

        Assert.Equal(
            $$"""{"accounts":[{"accountId":"{{device.AccountId}}","displayName":"Anna","createdAt":{{Start.AddMinutes(1).ToUnixTimeMilliseconds()}},"balance":30,"isPaidByOther":false,"isRefundLocked":false,"isLocked":false}],"hasMore":false}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
    }

    [Fact]
    public async Task SearchAccounts_SeveralHits_SortsWholeNamesFirstThenByNameAndCreation()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var longerName = await AdminAccountSteps.SignInAsync(api, "Annabell");
        var olderAccount = await AdminAccountSteps.SignInAsync(api, "Anna");
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        var newerAccount = await AdminAccountSteps.SignInAsync(api, "Anna");
        var earlierName = await AdminAccountSteps.SignInAsync(api, "Alexanna");

        var result = await admin.FindAccountsAsync("anna");

        Assert.Equal(
            [olderAccount.AccountId, newerAccount.AccountId, earlierName.AccountId, longerName.AccountId],
            result.Accounts.Select(account => account.AccountId)
        );
    }

    [Fact]
    public async Task SearchAccounts_MoreThan25Hits_ReturnsTheFirst25AndThatThereAreMore()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var names = Enumerable.Range(10, 25).Select(number => $"Hit {number}").ToList();
        foreach (var name in names)
        {
            await AdminAccountSteps.SignInAsync(api, name);
        }

        var allHits = await admin.FindAccountsAsync("hit");
        await AdminAccountSteps.SignInAsync(api, "Hit 35");
        var firstHits = await admin.FindAccountsAsync("hit");

        Assert.Equal(names, allHits.Accounts.Select(account => account.DisplayName));
        Assert.False(allHits.HasMore);
        Assert.Equal(names, firstHits.Accounts.Select(account => account.DisplayName));
        Assert.True(firstHits.HasMore);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"term":null}""")]
    [InlineData("""{"term":""}""")]
    [InlineData("""{"term":"   "}""")]
    [InlineData("""{"term":"an\u0000na"}""")]
    [InlineData("""{"term":"an\nna"}""")]
    [InlineData("""{"term":"annaannaannaannaannaannaannaannaannaannaa"}""")]
    public async Task SearchAccounts_TermMissingOrNoPossiblePartOfAName_ReturnsInvalidRequest(string? body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        using var response = await admin.PostJsonAsync(AdminAccountSteps.SearchPath, body);

        await AssertProblemWithoutValuesAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Theory]
    [InlineData("unknown")]
    [InlineData("beingDeleted")]
    [InlineData("deleted")]
    public async Task AccountEndpoints_AccountUnknownOrDeleted_NeitherFindNorCorrectIt(string state)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await AdminAccountSteps.SignInAsync(api, "Anna");
        var accountId = await AdminAccountSteps.EndAccountAsync(api, device, state);

        var hitsOfId = await admin.FindAccountsAsync(accountId.ToString());
        var hitsOfName = await admin.FindAccountsAsync(state == "unknown" ? "Berta" : "Anna");
        using var credits = await admin.GetAccountCreditsAsync(accountId);
        using var bookings = await admin.GetAccountBookingsAsync(accountId);
        using var correction = await admin.CorrectCreditsAsync(accountId, 5);

        Assert.All([hitsOfId, hitsOfName], result => Assert.Equal((0, false), (result.Accounts.Count, result.HasMore)));
        await AssertProblemWithoutValuesAsync(credits, HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
        await AssertProblemWithoutValuesAsync(bookings, HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
        await AssertProblemWithoutValuesAsync(correction, HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
        Assert.Empty((await CreditQueries.ReadAsync(api, accountId)).Corrections);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"accountId":null}""")]
    public async Task GetAccountCredits_WithoutAccountId_ReturnsInvalidRequest(string? body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        using var response = await admin.PostJsonAsync(AdminAccountSteps.CreditsPath, body);

        await AssertProblemWithoutValuesAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Fact]
    public async Task GetAccountCredits_CorrectionsOfSeveralAuthors_ReturnsAccountAndThemNewestFirstWithoutTheIdsOfTheAuthors()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var formerAdmin = await SignInAdminAsync(api);
        await admin.SetDisplayNameAsync("Berta").SucceedAsync();
        var device = await AdminAccountSteps.SignInAsync(api, "Anna");
        await formerAdmin.CorrectCreditsAsync(device.AccountId, 5, "  first reason ").SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await admin.CorrectCreditsAsync(device.AccountId, -15, "second reason").SucceedAsync();
        await admin.CorrectCreditsAsync(admin.AccountId, 7, "reason of another account").SucceedAsync();
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        using var response = await admin.GetAccountCreditsAsync(device.AccountId);

        Assert.Equal(
            $$"""{"account":{"accountId":"{{device.AccountId}}","displayName":"Anna","createdAt":{{Start.ToUnixTimeMilliseconds()}},"balance":20,"isPaidByOther":false,"isRefundLocked":false,"isLocked":false},"corrections":[{"amount":-15,"reason":"second reason","bookedAt":{{Start.AddMinutes(1).ToUnixTimeMilliseconds()}},"authorDisplayName":"Berta"},{"amount":5,"reason":"first reason","bookedAt":{{Start.ToUnixTimeMilliseconds()}},"authorDisplayName":null}]}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
    }

    [Fact]
    public async Task ListCreditBookings_OrderAndCorrections_ReturnsThemNewestFirstWithoutTheIdsOfTheAuthors()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var formerAdmin = await SignInAdminAsync(api);
        await admin.SetDisplayNameAsync("Berta").SucceedAsync();
        var device = await AdminAccountSteps.SignInAsync(api, "Anna");
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await CreditSteps.DebitAsync(api, device.AccountId, "order", 4);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await formerAdmin.CorrectCreditsAsync(device.AccountId, 5, "first reason").SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await admin.CorrectCreditsAsync(device.AccountId, -15, "second reason").SucceedAsync();
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        using var response = await admin.GetAccountBookingsAsync(device.AccountId);

        Assert.Equal(
            $$"""{"account":{"accountId":"{{device.AccountId}}","displayName":"Anna","createdAt":{{ToMilliseconds(0)}},"balance":16,"isPaidByOther":false,"isRefundLocked":false,"isLocked":false},"bookings":[{"kind":"correction","cause":null,"actionKind":null,"amount":-15,"bookedAt":{{ToMilliseconds(3)}},"isOrderedByOther":false,"reason":"second reason","authorDisplayName":"Berta"},{"kind":"correction","cause":null,"actionKind":null,"amount":5,"bookedAt":{{ToMilliseconds(2)}},"isOrderedByOther":false,"reason":"first reason","authorDisplayName":null},{"kind":"debit","cause":null,"actionKind":"refineShoppingListItem","amount":-4,"bookedAt":{{ToMilliseconds(1)}},"isOrderedByOther":false,"reason":null,"authorDisplayName":null},{"kind":"startingCredits","cause":null,"actionKind":null,"amount":30,"bookedAt":{{ToMilliseconds(0)}},"isOrderedByOther":false,"reason":null,"authorDisplayName":null}],"nextCursor":null}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );

        static long ToMilliseconds(int minutes) => Start.AddMinutes(minutes).ToUnixTimeMilliseconds();
    }

    [Fact]
    public async Task ListCreditBookings_SeveralPages_ReturnsEachBookingOnceNewestFirst()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        for (var amount = 1; amount <= 60; amount++)
        {
            api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
            await CreditSteps.CorrectAsync(api, admin.AccountId, $"correction-{amount}", amount, $"reason {amount}");
        }

        var first = await admin.ReadAccountBookingsAsync(admin.AccountId);
        var second = await admin.ReadAccountBookingsAsync(admin.AccountId, first.NextCursor);

        Assert.Equal(50, first.Bookings.Count);
        Assert.Null(second.NextCursor);
        Assert.Equal(
            [.. Enumerable.Range(1, 60).Reverse().Select(amount => (amount, $"reason {amount}")), (StartingCredits, null)],
            first.Bookings.Concat(second.Bookings).Select(booking => (booking.Amount, booking.Reason))
        );
        Assert.Equal(second.Account.Balance, first.Bookings.Concat(second.Bookings).Sum(booking => booking.Amount));
    }

    [Fact]
    public async Task ListCreditBookings_PayerOfASharedSubscription_MarksTheOrdersOfOthersAndExplainsTheBalance()
    {
        await using var api = await SharedSubscriptionSteps.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (payer, members) = await SharedSubscriptionSteps.SignInSharedAsync(api, memberCount: 2);
        await CreditSteps.DebitAsync(api, payer.AccountId, "order", 1);
        await CreditSteps.DebitAsync(api, members[0].AccountId, "order", 2);
        await CreditSteps.ReverseAsync(api, members[0].AccountId, "order");
        await CreditSteps.DebitAsync(api, members[1].AccountId, "order", 3);
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(members[1].AuthUserId));

        var page = await admin.ReadAccountBookingsAsync(payer.AccountId);

        Assert.Equal(
            [(-3, true), (-2, true), (-1, false), (2, true)],
            page.Bookings.Where(booking => booking.ActionKind is not null).Select(booking => (booking.Amount, booking.IsOrderedByOther)).Order()
        );
        Assert.DoesNotContain(page.Bookings, booking => booking is { ActionKind: null, IsOrderedByOther: true });
        Assert.Equal(page.Account.Balance, page.Bookings.Sum(booking => booking.Amount));
    }

    [Fact]
    public async Task ListCreditBookings_MemberOfASharedSubscription_ReturnsThoseOfItsOwnBalance()
    {
        await using var api = await SharedSubscriptionSteps.StartAsync(connectionString, $$"""{"StartingCredits":{{StartingCredits}}}""");
        var admin = await SignInAdminAsync(api);
        var (_, members) = await SharedSubscriptionSteps.SignInSharedAsync(api, memberCount: 1);
        await CreditSteps.DebitAsync(api, members[0].AccountId, "paid by the payer", 2);
        await CreditSteps.CorrectAsync(api, members[0].AccountId, "credit", 12);

        var page = await admin.ReadAccountBookingsAsync(members[0].AccountId);

        Assert.Equal((12, true), (page.Account.Balance, page.Account.IsPaidByOther));
        Assert.Equal([-StartingCredits, 12, StartingCredits], page.Bookings.Select(booking => booking.Amount).Order());
    }

    [Fact]
    public async Task ListCreditBookings_ExpiryDueButNotBooked_ReturnsIt()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var expiresAt = Start.AddDays(1);
        await CreditSteps.GrantAsync(api, admin.AccountId, "quota", 10, expiresAt);
        api.TimeProvider.SetUtcNow(expiresAt.AddHours(1));

        var page = await admin.ReadAccountBookingsAsync(admin.AccountId);

        Assert.Equal(StartingCredits, page.Account.Balance);
        Assert.Equal(("expiry", "date", -10, expiresAt.ToUnixTimeMilliseconds()), GetExpiry(page.Bookings[0]));
        Assert.Equal(page.Account.Balance, page.Bookings.Sum(booking => booking.Amount));

        static (string, string?, int, long) GetExpiry(AdminCreditBookingResponse booking) =>
            (booking.Kind, booking.Cause, booking.Amount, booking.BookedAt);
    }

    [Fact]
    public async Task ListCreditBookings_ExpiryWithoutChangeOfBalance_IsNotReturned()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        await CreditSteps.DebitAsync(api, admin.AccountId, "order", StartingCredits);
        await CreditSteps.ExpireStartingCreditsAsync(api, admin.AccountId);
        Assert.Contains((await CreditQueries.ReadAsync(api, admin.AccountId)).Bookings, booking => booking.Amount == 0);

        var page = await admin.ReadAccountBookingsAsync(admin.AccountId);

        Assert.Equal(["debit", "startingCredits"], page.Bookings.Select(booking => booking.Kind).Order());
    }

    [Fact]
    public async Task ListCreditBookings_KindsOfNewerVersion_AreReturnedAsStored()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        await Administration.SetCreditBookingKindsAsync(admin.AccountId, "futureKind", "futureCause", "futureAction");

        var booking = Assert.Single((await admin.ReadAccountBookingsAsync(admin.AccountId)).Bookings);

        Assert.Equal(("futureKind", "futureCause", "futureAction"), (booking.Kind, booking.Cause, booking.ActionKind));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"cursor":null}""")]
    [InlineData("""{"accountId":"ACCOUNT","cursor":""}""")]
    [InlineData("""{"accountId":"ACCOUNT","cursor":"no cursor"}""")]
    public async Task ListCreditBookings_AccountMissingOrCursorUnreadable_ReturnsInvalidRequest(string? body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        using var response = await admin.PostJsonAsync(AdminAccountSteps.BookingsPath, body?.Replace("ACCOUNT", admin.AccountId.ToString()));

        await AssertProblemWithoutValuesAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Theory]
    [InlineData(true, HttpStatusCode.Gone, TestProblemTypes.AccountGone)]
    [InlineData(false, HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound)]
    public async Task ListCreditBookings_DeletionStartsWhileReading_TellsTheOwnFromAnotherAccount(
        bool isOwnAccount,
        HttpStatusCode expectedStatusCode,
        string expectedProblemType
    )
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var accountId = isOwnAccount ? admin.AccountId : await api.GetMeAsync(SyncTestDevice.CreateAuthUserId());
        await using var bookings = await Administration.LockCreditBookingsTableAgainstReadsAsync();
        var page = admin.GetAccountBookingsAsync(accountId);
        await Administration.WaitForLockWaitersAsync(1);
        await using var deletionMarker = await Administration.BeginUserDeletionMarkerAsync(accountId);
        await deletionMarker.CommitAsync();

        await bookings.CommitAsync();

        using var response = await page;
        await AssertProblemWithoutValuesAsync(response, expectedStatusCode, expectedProblemType);
    }

    [Fact]
    public async Task CorrectCredits_OwnAccount_BooksWithItselfAsAuthor()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        var account = await admin.CorrectCreditsAsync(admin.AccountId, 12, "own reason").ReadBodyAsync<AdminAccountResponse>();

        Assert.Equal(CreateResponse(admin.AccountId, admin.DisplayName, StartingCredits + 12), account);
        var credits = await admin.ReadAccountCreditsAsync(admin.AccountId);
        Assert.Equal(account, credits.Account);
        Assert.Equal(
            new AdminCreditCorrectionResponse(12, "own reason", Start.ToUnixTimeMilliseconds(), admin.DisplayName),
            Assert.Single(credits.Corrections)
        );
    }

    [Fact]
    public async Task CorrectCredits_LargestAmountsAndLongestReason_BooksThem()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var reason = new string('r', 200);

        var credited = await admin.CorrectCreditsAsync(device.AccountId, 1_000_000, $" {reason} ").ReadBodyAsync<AdminAccountResponse>();
        var deducted = await admin.CorrectCreditsAsync(device.AccountId, -1_000_000, reason).ReadBodyAsync<AdminAccountResponse>();

        Assert.Equal((StartingCredits + 1_000_000, StartingCredits), (credited.Balance, deducted.Balance));
        Assert.All((await admin.ReadAccountCreditsAsync(device.AccountId)).Corrections, correction => Assert.Equal(reason, correction.Reason));
    }

    [Theory]
    [InlineData("0", "\"made-up reason\"")]
    [InlineData("null", "\"made-up reason\"")]
    [InlineData("1000001", "\"made-up reason\"")]
    [InlineData("-1000001", "\"made-up reason\"")]
    [InlineData("4294967297", "\"made-up reason\"")]
    [InlineData("5", "null")]
    [InlineData("5", "\"\"")]
    [InlineData("5", "\"   \"")]
    [InlineData("5", "\"made-up\\u0000reason\"")]
    [InlineData("5", null)]
    public async Task CorrectCredits_AmountOrReasonNotAllowed_RejectsWithoutBooking(string amount, string? reason)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        await AssertInvalidCorrectionAsync(
            api,
            admin,
            $$"""{"accountId":"{{admin.AccountId}}","amount":{{amount}},"reason":{{reason ?? $"\"{new string('r', 201)}\""}}}""",
            Guid.NewGuid().ToString()
        );
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"amount":5,"reason":"made-up reason"}""")]
    [InlineData("""{"accountId":"ACCOUNT","reason":"made-up reason"}""")]
    [InlineData("""{"accountId":"ACCOUNT","amount":5}""")]
    public async Task CorrectCredits_IncompleteBody_RejectsWithoutBooking(string? body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        await AssertInvalidCorrectionAsync(api, admin, body?.Replace("ACCOUNT", admin.AccountId.ToString()), Guid.NewGuid().ToString());
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("correction")]
    [InlineData("0190c8a0-0000-7000-8000-000000000000")]
    [InlineData("{6f9619ff-8b86-4d01-b42d-00cf4fc964ff}")]
    public async Task CorrectCredits_OperationIdMissingOrNoUuidOfVersion4_RejectsWithoutBooking(string? operationIdHeader)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        await AssertInvalidCorrectionAsync(
            api,
            admin,
            $$"""{"accountId":"{{admin.AccountId}}","amount":5,"reason":"made-up reason"}""",
            operationIdHeader
        );
    }

    [Fact]
    public async Task CorrectCredits_DeductionAboveTheBalance_ReturnsTheBalanceWithoutBooking()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        using var response = await admin.CorrectCreditsAsync(device.AccountId, -(StartingCredits + 1));

        var problem = await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Conflict, TestProblemTypes.CreditBalanceInsufficient);
        Assert.Equal(StartingCredits, problem.GetProperty("balance").GetInt64());
        Assert.Equal(
            ["balance", "status", "title", "traceId", "type"],
            problem.EnumerateObject().Select(member => member.Name).Order(StringComparer.Ordinal)
        );
        await AssertOnlyStartingCreditsAsync(api, device.AccountId);
    }

    [Theory]
    [InlineData(5)]
    [InlineData(-5)]
    [InlineData(-21)]
    public async Task CorrectCredits_AccountLockedAfterRefund_ReturnsOwnProblemWithoutBooking(int amount)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await AdminAccountSteps.SignInAsync(api, "Anna");
        await CreditSteps.GrantAsync(api, device.AccountId, "refunded", 10);
        await CreditSteps.DebitAsync(api, device.AccountId, "debit", 1);
        await CreditSteps.RefundAsync(api, device.AccountId, "refunded");
        await CreditSteps.GrantAsync(api, device.AccountId, "grant", 20);

        using var response = await admin.CorrectCreditsAsync(device.AccountId, amount);

        await AssertProblemWithoutValuesAsync(response, HttpStatusCode.Conflict, TestProblemTypes.CreditBalanceLocked);
        var lockedAccount = CreateResponse(device.AccountId, "Anna", balance: 20) with { IsRefundLocked = true };
        Assert.Equal(lockedAccount, Assert.Single((await admin.FindAccountsAsync("Anna")).Accounts));
        var credits = await admin.ReadAccountCreditsAsync(device.AccountId);
        Assert.Equal(lockedAccount, credits.Account);
        Assert.Empty(credits.Corrections);
    }

    [Fact]
    public async Task CorrectCredits_RepeatedOperation_BooksOnceAndReturnsTheCurrentState()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await AdminAccountSteps.SignInAsync(api, "Anna");
        var operationId = Guid.NewGuid();
        await admin.CorrectCreditsAsync(device.AccountId, -StartingCredits, operationId: operationId).SucceedAsync();
        await admin.CorrectCreditsAsync(device.AccountId, 4).SucceedAsync();

        var repetition = await admin
            .CorrectCreditsAsync(device.AccountId, -StartingCredits, operationId: operationId)
            .ReadBodyAsync<AdminAccountResponse>();

        Assert.Equal(CreateResponse(device.AccountId, "Anna", balance: 4), repetition);
        Assert.Equal([-StartingCredits, 4], await ReadCorrectionAmountsAsync(admin, device.AccountId));
    }

    [Theory]
    [InlineData(7)]
    [InlineData(-StartingCredits)]
    public async Task CorrectCredits_SameOperationConcurrently_BooksOnce(int amount)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await AdminAccountSteps.SignInAsync(api, "Anna");
        var operationId = Guid.NewGuid();

        var accounts = await Task.WhenAll(
            Enumerable
                .Range(0, 10)
                .Select(_ =>
                    admin.CorrectCreditsAsync(device.AccountId, amount, operationId: operationId).ReadBodyAsync<AdminAccountResponse>()
                )
        );

        Assert.All(accounts, account => Assert.Equal(CreateResponse(device.AccountId, "Anna", StartingCredits + amount), account));
        Assert.Equal([amount], await ReadCorrectionAmountsAsync(admin, device.AccountId));
    }

    [Theory]
    [InlineData(7, true)]
    [InlineData(7, false)]
    [InlineData(-StartingCredits, true)]
    [InlineData(-StartingCredits, false)]
    public async Task CorrectCredits_AnswerOfTheCommitIsLost_BooksOnce(int amount, bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await StartApiAsync(commits);
        var admin = await SignInAdminAsync(api);
        var device = await AdminAccountSteps.SignInAsync(api, "Anna");
        commits.CommitsUntilLoss = 1;

        var account = await admin.CorrectCreditsAsync(device.AccountId, amount).ReadBodyAsync<AdminAccountResponse>();

        Assert.Equal(0, commits.CommitsUntilLoss);
        Assert.Equal(CreateResponse(device.AccountId, "Anna", StartingCredits + amount), account);
        Assert.Equal([amount], await ReadCorrectionAmountsAsync(admin, device.AccountId));
    }

    [Theory]
    [InlineData(true, HttpStatusCode.Gone, TestProblemTypes.AccountGone)]
    [InlineData(false, HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound)]
    public async Task CorrectCredits_AccountDeletedMeanwhile_TellsTheOwnFromAnotherAccount(
        bool isOwnAccount,
        HttpStatusCode expectedStatusCode,
        string expectedProblemType
    )
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var accountId = isOwnAccount ? admin.AccountId : await api.GetMeAsync(SyncTestDevice.CreateAuthUserId());
        await using var deletion = await Administration.BeginUserDeletionAsync(accountId);
        var correction = admin.CorrectCreditsAsync(accountId, 5);
        await Administration.WaitForLockWaitersAsync(1);

        await deletion.CommitAsync();

        using var response = await correction;
        await AssertProblemWithoutValuesAsync(response, expectedStatusCode, expectedProblemType);
        Assert.Empty((await CreditQueries.ReadAsync(api, accountId)).Bookings);
    }

    [Fact]
    public async Task AccountEndpoints_AccountLocked_ShowTheLock()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await AdminAccountSteps.SignInAsync(api, "Anna");
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        var corrected = await admin.CorrectCreditsAsync(device.AccountId, 12).ReadBodyAsync<AdminAccountResponse>();

        Assert.Equal(CreateResponse(device.AccountId, "Anna", StartingCredits + 12) with { IsLocked = true }, corrected);
        Assert.Equal(corrected, Assert.Single((await admin.FindAccountsAsync("Anna")).Accounts));
        Assert.Equal(corrected, (await admin.ReadAccountCreditsAsync(device.AccountId)).Account);
    }

    [Fact]
    public async Task AccountEndpoints_MemberOfASharedSubscription_ShowAndCorrectItsOwnBalance()
    {
        await using var api = await SharedSubscriptionSteps.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (payer, members) = await SharedSubscriptionSteps.SignInSharedAsync(api, memberCount: 1);
        var member = members[0];
        var payerBefore = Assert.Single((await admin.FindAccountsAsync(payer.AccountId.ToString())).Accounts);

        var corrected = await admin.CorrectCreditsAsync(member.AccountId, 12).ReadBodyAsync<AdminAccountResponse>();

        Assert.Equal(CreateResponse(member.AccountId, member.DisplayName, balance: 12) with { IsPaidByOther = true }, corrected);
        Assert.Equal(corrected, Assert.Single((await admin.FindAccountsAsync(member.AccountId.ToString())).Accounts));
        Assert.Equal(corrected, (await admin.ReadAccountCreditsAsync(member.AccountId)).Account);
        Assert.False(payerBefore.IsPaidByOther);
        Assert.Equal(payerBefore, (await admin.ReadAccountCreditsAsync(payer.AccountId)).Account);
        await member.LeaveSubscriptionAsync().SucceedAsync();
        Assert.Equal(corrected with { IsPaidByOther = false }, (await admin.ReadAccountCreditsAsync(member.AccountId)).Account);
    }

    private Task<ApiHost> StartApiAsync(LostCommitAnswer? commits = null) =>
        ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?>
            {
                ["Billing:Defaults"] = BillingDefaultsJson.With($$"""{"StartingCredits":{{StartingCredits}}}"""),
                ["Database:MaxRetryDelay"] = "00:00:00.010",
            },
            interceptor: commits
        );

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);

    private static AdminAccountResponse CreateResponse(Guid accountId, string? displayName, long balance = StartingCredits) =>
        new(accountId, displayName, Start.ToUnixTimeMilliseconds(), balance, IsPaidByOther: false, IsRefundLocked: false, IsLocked: false);

    private static async Task<IEnumerable<int>> ReadCorrectionAmountsAsync(SyncTestDevice admin, Guid accountId) =>
        (await admin.ReadAccountCreditsAsync(accountId)).Corrections.Select(correction => correction.Amount).Order();

    private static async Task AssertInvalidCorrectionAsync(ApiHost api, SyncTestDevice admin, string? body, string? operationIdHeader)
    {
        using var response = await admin.PostJsonAsync(AdminAccountSteps.CorrectionsPath, body, operationIdHeader);

        await AssertProblemWithoutValuesAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        await AssertOnlyStartingCreditsAsync(api, admin.AccountId);
    }

    private static async Task AssertOnlyStartingCreditsAsync(ApiHost api, Guid accountId) =>
        Assert.Equal(StartingCredits, Assert.Single((await CreditQueries.ReadAsync(api, accountId)).Bookings).Amount);

    // Nothing beyond these members, so neither the term nor the reason
    private static async Task AssertProblemWithoutValuesAsync(HttpResponseMessage response, HttpStatusCode statusCode, string problemType)
    {
        var problem = await SyncTestDevice.AssertProblemAsync(response, statusCode, problemType);
        Assert.Equal(
            ["status", "title", "traceId", "type"],
            problem.EnumerateObject().Select(member => member.Name).Order(StringComparer.Ordinal)
        );
    }
}
