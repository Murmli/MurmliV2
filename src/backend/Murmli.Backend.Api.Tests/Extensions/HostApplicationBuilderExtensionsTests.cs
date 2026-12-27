using System.Net;
using System.Net.Http.Headers;
using Microsoft.AspNetCore.Builder;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Extensions;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;
using Murmli.Backend.Data;
using Murmli.Backend.Sync.Accounts;
using Murmli.Backend.Sync.Configuration;
using Murmli.Backend.Sync.Extensions;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Extensions;

public class HostApplicationBuilderExtensionsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string InvalidInvitationLinkBaseAddressError =
        "Sharing:InvitationLinkBaseAddress must be an absolute https address with the path / and without query or fragment.";

    private const string BillingDefaultsShapeError = "Billing:Defaults must be a JSON object that names each setting once.";

    private const string StartingCreditsDefaultError = "Billing:Defaults must contain a valid value for StartingCredits.";

    private const string InvalidDataProtectionCertificateError =
        "DataProtection:Certificate must be a base64 encoded PKCS#12 file with an RSA private key and without a password.";

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task AddApi_ExplicitAuthorizationWithToken_ReturnsOk()
    {
        await using var api = await ApiHost.StartAsync(connectionString, mapExplicitlyAuthorizedEndpoint: true);

        using var response = await SendAsync(api, ApiHost.ExplicitlyAuthorizedEndpointPath, TestTokens.Create("100000000000000001"));

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Theory]
    [InlineData(ApiHost.ExplicitlyAuthorizedEndpointPath)]
    [InlineData("/v1/users/me")]
    public async Task AddApi_TokenWithoutSubject_ReturnsForbidden(string path)
    {
        await using var api = await ApiHost.StartAsync(connectionString, mapExplicitlyAuthorizedEndpoint: true);

        using var response = await SendAsync(api, path, TestTokens.CreateWithoutSubject());

        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
    }

    [Theory]
    [InlineData("Database:MaxRetryCount", "11", "MaxRetryCount")]
    [InlineData("Database:MaxRetryDelay", "00:00:31", "MaxRetryDelay")]
    [InlineData("Database:MaxPoolSize", "0", "MaxPoolSize")]
    public async Task AddApi_DatabaseOptionInvalid_FailsOptionsValidationWhenResolvingContext(string key, string value, string expectedError)
    {
        await using var application = CreateApiBuilder(new Dictionary<string, string?> { [key] = value }).Build();
        await using var scope = application.Services.CreateAsyncScope();

        var exception = Assert.Throws<OptionsValidationException>(() => scope.ServiceProvider.GetRequiredService<MurmliDbContext>());

        Assert.Contains(expectedError, exception.Message);
    }

    [Fact]
    public async Task AddApi_DatabaseMaxPoolSizeSet_AppliesItToTheConnection()
    {
        await using var application = CreateApiBuilder(new Dictionary<string, string?> { ["Database:MaxPoolSize"] = "20" }).Build();

        Assert.Equal(20, await ReadMaxPoolSizeAsync(application));
    }

    [Fact]
    public async Task AddApi_DatabaseMaxPoolSizeUnset_KeepsNpgsqlDefault()
    {
        await using var application = CreateApiBuilder().Build();

        Assert.Equal(100, await ReadMaxPoolSizeAsync(application));
    }

    [Fact]
    public async Task AddApi_SyncFieldNullabilityDiffersFromModel_FailsOptionsValidation()
    {
        var builder = CreateSyncTestApiBuilder();
        builder.Services.AddSyncDataType<NullableTitleNoteType>();
        await using var application = builder.Build();

        var exception = Assert.Throws<OptionsValidationException>(() =>
            application.Services.GetRequiredService<IOptions<SyncOptions>>().Value
        );

        Assert.Contains("brokenNote", exception.Message);
        Assert.Contains("title", exception.Message);
    }

    [Theory]
    [InlineData("rootInPersonalScope", "'personalRootNote' is a scope root of the scope kind 'personal'")]
    [InlineData("sharedKindWithoutRoot", "The scope kind 'testBoard' has no scope root type.")]
    [InlineData("sharedKindWithTwoRoots", "The scope kind 'testBoard' has more than one scope root type: 'testBoard', 'secondBoard'.")]
    [InlineData("fillTypeMismatch", "uses the fill ActingMemberOnApply, which needs a property of type Guid?")]
    [InlineData(
        "commandTimeFillTypeMismatch",
        "The server field 'createdAt' of the data type 'misfilledTimeCard' (MisfilledTimeCardType) uses the fill CommandTimeOnCreate, which needs a property of type DateTimeOffset"
    )]
    [InlineData(
        "commandTimeOnApplyFillTypeMismatch",
        "The server field 'changedAt' of the data type 'misfilledChangeTimeCard' (MisfilledChangeTimeCardType) uses the fill CommandTimeOnApply, which needs a property of type DateTimeOffset"
    )]
    [InlineData(
        "memberReferenceOnDeviceField",
        "The field 'changedBy' of the data type 'deviceReferenceCard' (DeviceReferenceCardType) is a member reference"
    )]
    [InlineData(
        "memberReferenceForeignKeyWithoutField",
        "The foreign key fk_cards_member_entries_done_by_member_id of the data type 'undeclaredReferenceCard' (UndeclaredReferenceCardType) references member entries, but its property DoneByMemberId binds no MemberReference server field."
    )]
    [InlineData(
        "createOnlyKeyWithoutRequiredOnCreate",
        "The field 'category' of the data type 'optionalCreateOnlyKeyCard' (OptionalCreateOnlyKeyCardType) has no default on create, so it must be RequiredOnCreate."
    )]
    [InlineData(
        "emptyRejectingPatternWithoutRequiredOnCreate",
        "The field 'text' of the data type 'optionalPatternTextCard' (OptionalPatternTextCardType) has no default on create, so it must be RequiredOnCreate."
    )]
    [InlineData(
        "timestampServerFieldWithoutFill",
        "The server field 'createdAt' of the data type 'unfilledCard' (UnfilledCreatedAtCardType) has no default on create"
    )]
    [InlineData("ownedScopeLimitOnNonRoot", "Sync:DataTypes:testNote:MaxOwnedScopesPerAccount applies only to scope root types.")]
    [InlineData("ownedScopeLimitBelowOne", "Sync:DataTypes:testBoard:MaxOwnedScopesPerAccount must be at least 1.")]
    [InlineData("memberLimitOnNonRoot", "Sync:DataTypes:testNote:MaxMembersPerScope applies only to scope root types.")]
    [InlineData("memberLimitBelowTwo", "Sync:DataTypes:testBoard:MaxMembersPerScope must be at least 2.")]
    [InlineData("rootWithoutScopeLabel", "The data type 'secondBoard' (SecondRootBoardType) is a scope root, so it must call ScopeLabel.")]
    [InlineData("scopeRootBelowOne", "The data type 'zeroRootBoard' (ZeroRootBoardType) must call ScopeRoot with a value of at least 1.")]
    [InlineData("singletonScopeRoot", "The data type 'rootPreference' (RootPreferenceType) calls both SingletonInScope and ScopeRoot.")]
    [InlineData("recordLimitOnSingleton", "Sync:DataTypes:testPreference:MaxRecordsPerScope does not apply to singleton types.")]
    [InlineData(
        "createRoleBelowSetFieldsRole",
        "The data type 'lowerCreateRoleCard' (LowerCreateRoleCardType) requires the role 'member' for create, which does not satisfy the role 'owner' for setFields"
    )]
    [InlineData(
        "serverWrittenTypeWithFieldGroup",
        "The data type 'groupedServerWrittenPreference' (GroupedServerWrittenPreferenceType) is written only by the server, so it must not declare Field, Group or CreateOnly."
    )]
    [InlineData(
        "serverWrittenTypeWithoutServerField",
        "The data type 'fieldlessServerWrittenPreference' (FieldlessServerWrittenPreferenceType) is written only by the server, so it must declare at least one ServerField."
    )]
    [InlineData(
        "withoutAccountNameContributor",
        "Exactly one ISyncAccountNameContributor must be registered with AddSyncAccountNameContributor, but 0 are."
    )]
    [InlineData(
        "twoAccountNameContributors",
        "Exactly one ISyncAccountNameContributor must be registered with AddSyncAccountNameContributor, but 2 are."
    )]
    [InlineData("withoutAccountAccessSource", "One ISyncAccountAccessSource must be registered with AddSyncAccountAccessSource.")]
    public async Task AddApi_SyncDataTypeRegistrationBroken_FailsOptionsValidation(string scenario, string expectedError)
    {
        var builder = CreateSyncTestApiBuilder(BrokenConfigurationOf(scenario));
        AddBrokenRegistration(builder, scenario);
        await using var application = builder.Build();

        var exception = Assert.Throws<OptionsValidationException>(() =>
            application.Services.GetRequiredService<IOptions<SyncOptions>>().Value
        );

        Assert.Contains(expectedError, exception.Message);
    }

    [Fact]
    public async Task AddApi_CreateRoleUnknownToCore_PassesOptionsValidation()
    {
        var builder = CreateSyncTestApiBuilder();
        builder.Services.AddSyncDataType<TestBoardType>().AddSyncDataType<ClosedCreateCardType>();
        await using var application = builder.Build();

        var exception = Record.Exception(() => application.Services.GetRequiredService<IOptions<SyncOptions>>().Value);

        Assert.Null(exception);
    }

    [Theory]
    [InlineData("Sync:FullStateCompressionLevel", "5", "FullStateCompressionLevel")]
    [InlineData("Sync:Cleanup:SafetyMargin", "00:04:59", "Sync:Cleanup:SafetyMargin must be at least Sync:ClockAheadTolerance plus Sync:RequestDeadline.")]
    [InlineData("Sync:Cleanup:SafetyMargin", "00:05:44", "Sync:Cleanup:SafetyMargin must be at least Sync:ClockAheadTolerance plus Sync:RequestDeadline.")]
    [InlineData("Sync:Cleanup:LeaseDuration", "00:01:59", "LeaseDuration")]
    [InlineData("Sync:RateLimits:AccountCommandsPerHour", "499", "Sync:RateLimits:AccountCommandsPerHour must be at least Sync:MaxCommandsPerRequest.")]
    [InlineData("Sync:RateLimits:DeviceRequestsPerMinute", "0", "DeviceRequestsPerMinute")]
    [InlineData("Sync:RateLimits:AccountRequestsPerMinute", "0", "AccountRequestsPerMinute")]
    [InlineData("Sync:Membership:MaxForeignScopesPerAccount", "0", "MaxForeignScopesPerAccount")]
    [InlineData("Sync:RateLimits:LiveConnectsPerDevicePerMinute", "0", "LiveConnectsPerDevicePerMinute")]
    [InlineData("Sync:Live:HeartbeatSeconds", "121", "HeartbeatSeconds")]
    [InlineData("Sync:Live:MaxDuration", "00:00:00.099", "MaxDuration")]
    [InlineData("Sync:Live:MaxDurationSpread", "-00:00:01", "MaxDurationSpread")]
    [InlineData("Sync:Live:ShutdownReconnectWindowSeconds", "-1", "ShutdownReconnectWindowSeconds")]
    [InlineData("Sync:Live:UnannouncedReconnectWindowSeconds", "0", "UnannouncedReconnectWindowSeconds")]
    [InlineData("Sync:Live:MaxConnectionsPerAccount", "0", "MaxConnectionsPerAccount")]
    [InlineData("Sync:Live:ConnectionLimitRetryAfter", "00:00:00.999", "ConnectionLimitRetryAfter")]
    [InlineData("Sync:Live:MaxDuration", "00:24:01", "Sync:Live:MaxDuration plus Sync:Live:MaxDurationSpread must be at most 00:29:00.")]
    [InlineData("Sync:Live:MaxDurationSpread", "00:09:01", "Sync:Live:MaxDuration plus Sync:Live:MaxDurationSpread must be at most 00:29:00.")]
    [InlineData("Sync:Live:SelfCheckInterval", "00:00:00.099", "SelfCheckInterval")]
    [InlineData("Sync:Live:SelfCheckInterval", "00:10:00.001", "SelfCheckInterval")]
    [InlineData("Sync:Live:SelfCheckTimeout", "00:00:00.099", "SelfCheckTimeout")]
    [InlineData("Sync:Live:SelfCheckTimeout", "00:01:00.001", "SelfCheckTimeout")]
    [InlineData("Sync:Live:SelfCheckInterval", "00:00:09.999", "Sync:Live:SelfCheckTimeout must be at most Sync:Live:SelfCheckInterval.")]
    [InlineData("Sync:Live:NudgeCoalescingWindow", "-00:00:00.001", "NudgeCoalescingWindow")]
    [InlineData("Sync:Live:NudgeCoalescingWindow", "00:00:10.001", "NudgeCoalescingWindow")]
    [InlineData("Sync:RequestDeadline", "00:01:00", "Sync:RequestDeadline must be shorter than the API's shutdown timeout of 60 seconds.")]
    [InlineData("Sync:RequestDeadline", "00:01:30", "Sync:RequestDeadline must be shorter than the API's shutdown timeout of 60 seconds.")]
    public async Task AddApi_SyncOptionInvalid_FailsOptionsValidation(string key, string value, string expectedError)
    {
        await using var application = CreateApiBuilder(new Dictionary<string, string?> { [key] = value }).Build();

        var exception = Assert.Throws<OptionsValidationException>(() =>
            application.Services.GetRequiredService<IOptions<SyncOptions>>().Value
        );

        Assert.Contains(expectedError, exception.Message);
    }

    [Theory]
    [InlineData("ShoppingLists:CheckedItemRetention", "00:00:59", "CheckedItemRetention")]
    [InlineData("Sharing:InvitationLinkBaseAddress", null, "InvitationLinkBaseAddress")]
    [InlineData("Sharing:InvitationLinkBaseAddress", "http://invite.test", InvalidInvitationLinkBaseAddressError)]
    [InlineData("Sharing:InvitationLinkBaseAddress", "https://invite.test/links", InvalidInvitationLinkBaseAddressError)]
    [InlineData("Sharing:InvitationLinkBaseAddress", "https://invite.test/?source=app", InvalidInvitationLinkBaseAddressError)]
    [InlineData("Sharing:InvitationLinkBaseAddress", "https://invite.test/#start", InvalidInvitationLinkBaseAddressError)]
    [InlineData("Billing:SettingsCacheDuration", "00:00:00.999", "SettingsCacheDuration")]
    [InlineData("Billing:SettingsCacheDuration", "00:10:00.001", "SettingsCacheDuration")]
    [InlineData("Billing:LockTimeout", "00:00:00", "LockTimeout")]
    [InlineData("Billing:LockTimeout", "00:00:30.001", "LockTimeout")]
    [InlineData("RevenueCat:WebhookAuthorization", "Bearer value", "RevenueCat:WebhookAuthorization must not be a bearer token.")]
    [InlineData("Admin:Origin", null, "Origin")]
    [InlineData("Admin:LocalTestUserId", "local-test-user", "Admin:LocalTestUserId grants admin access and must only be set in the environment Development.")]
    public async Task AddApi_OptionInvalid_FailsStartupValidation(string key, string? value, string expectedError)
    {
        await using var application = CreateStartableApiBuilder(key, value).Build();

        var exception = await Assert.ThrowsAsync<OptionsValidationException>(() => ValidateOnStartAsync(application));

        Assert.Contains(expectedError, exception.Message);
    }

    [Theory]
    [InlineData(null, BillingDefaultsShapeError)]
    [InlineData("", BillingDefaultsShapeError)]
    [InlineData("StartingCredits=918273645", BillingDefaultsShapeError)]
    [InlineData("918273645", BillingDefaultsShapeError)]
    [InlineData("[918273645]", BillingDefaultsShapeError)]
    [InlineData("""{"StartingCredits":1,"StartingCredits":918273645}""", BillingDefaultsShapeError)]
    [InlineData("{}", StartingCreditsDefaultError)]
    [InlineData("""{"startingCredits":1}""", StartingCreditsDefaultError)]
    [InlineData("""{"StartingCredits":null}""", StartingCreditsDefaultError)]
    [InlineData("""{"StartingCredits":{"Value":918273645}}""", StartingCreditsDefaultError)]
    [InlineData("""{"StartingCredits":"many918273645"}""", StartingCreditsDefaultError)]
    [InlineData("""{"StartingCredits":true}""", StartingCreditsDefaultError)]
    [InlineData("""{"StartingCredits":-918273645}""", StartingCreditsDefaultError)]
    [InlineData("""{"StartingCredits":918273645}""", StartingCreditsDefaultError)]
    [InlineData("""{"StartingCredits":1,"RefineShoppingListItemPrice":0}""", "Billing:Defaults must contain a valid value for RefineShoppingListItemPrice.")]
    [InlineData("""{"StartingCredits":1,"FutureSetting":[918273645]}""", "Billing:Defaults must contain a valid value for FutureSetting.")]
    [InlineData("""{"SharedSubscriptionMaximumPersons":0}""", "Billing:Defaults must contain a valid value for SharedSubscriptionMaximumPersons.")]
    [InlineData("""{"SharedSubscriptionInvitationLifetime":"00:00:59"}""", "Billing:Defaults must contain a valid value for SharedSubscriptionInvitationLifetime.")]
    [InlineData("""{"SharedSubscriptionJoinLifetime":"365.00:00:01"}""", "Billing:Defaults must contain a valid value for SharedSubscriptionJoinLifetime.")]
    [InlineData("""{"SubscriptionQuota.prodA":0}""", "Billing:Defaults must contain a valid value for SubscriptionQuota.prodA.")]
    [InlineData("""{"SubscriptionShareable.prodA":1}""", "Billing:Defaults must contain a valid value for SubscriptionShareable.prodA.")]
    public async Task AddApi_BillingDefaultsInvalid_FailsStartupValidationWithoutNamingTheValue(string? defaults, string expectedError)
    {
        await using var application = CreateStartableApiBuilder("Billing:Defaults", defaults).Build();

        var exception = await Assert.ThrowsAsync<OptionsValidationException>(() => ValidateOnStartAsync(application));

        Assert.Contains(expectedError, exception.Failures);
        Assert.DoesNotContain("918273645", exception.ToString());
    }

    [Theory]
    [InlineData(" ")]
    [InlineData(",")]
    [InlineData("918273645,")]
    [InlineData("918273645,,other")]
    [InlineData("918273645 other")]
    [InlineData("918273645ä")]
    [InlineData("918273645\"")]
    [InlineData("other,\"918273645")]
    public async Task AddApi_AnthropicApiKeysInvalid_FailsStartupValidationWithoutNamingTheValue(string apiKeys)
    {
        await using var application = CreateStartableApiBuilder("Anthropic:ApiKeys", apiKeys).Build();

        var exception = await Assert.ThrowsAsync<OptionsValidationException>(() => ValidateOnStartAsync(application));

        Assert.Contains("ApiKeys", exception.Message);
        Assert.DoesNotContain("918273645", exception.ToString());
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("none")]
    [InlineData("first-key")]
    [InlineData(" first-key , second-key ")]
    [InlineData("!#+-.~")]
    public async Task AddApi_AnthropicApiKeysValid_PassesStartupValidation(string? apiKeys)
    {
        await using var application = CreateStartableApiBuilder("Anthropic:ApiKeys", apiKeys).Build();

        Assert.Null(await Record.ExceptionAsync(() => ValidateOnStartAsync(application)));
    }

    [Theory]
    [InlineData("sk-ant-918273645", 16)]
    [InlineData("918273645 Sk-Ant-", 17)]
    [InlineData("918273645\0", 10)]
    [InlineData("918273645", 201)]
    public async Task AddApi_AnthropicModelInvalid_FailsStartupValidationWithoutNamingTheValue(string start, int length)
    {
        await using var application = CreateStartableApiBuilder("Anthropic:Model", start.PadRight(length, 'm')).Build();

        var exception = await Assert.ThrowsAsync<OptionsValidationException>(() => ValidateOnStartAsync(application));

        Assert.Contains("Anthropic:Model must be the ID of a model.", exception.Failures);
        Assert.DoesNotContain("918273645", exception.ToString());
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData(" ")]
    [InlineData("none")]
    [InlineData(" first-model ")]
    public async Task AddApi_AnthropicModelValid_PassesStartupValidation(string? model)
    {
        await using var application = CreateStartableApiBuilder("Anthropic:Model", model).Build();

        Assert.Null(await Record.ExceptionAsync(() => ValidateOnStartAsync(application)));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("918273645")]
    [InlineData("OTE4MjczNjQ1")]
    public async Task AddApi_DataProtectionCertificateInvalid_FailsStartupValidationWithoutNamingTheValue(string? certificate)
    {
        await using var application = CreateStartableApiBuilder("DataProtection:Certificate", certificate).Build();

        var exception = await Assert.ThrowsAsync<OptionsValidationException>(() => ValidateOnStartAsync(application));

        Assert.Contains(InvalidDataProtectionCertificateError, exception.Failures);
        Assert.DoesNotContain("918273645", exception.ToString());
        Assert.DoesNotContain("OTE4MjczNjQ1", exception.ToString());
    }

    [Fact]
    public async Task AddApi_DataProtectionCertificateWithoutRsaKey_FailsStartupValidation()
    {
        await using var application = CreateStartableApiBuilder("DataProtection:Certificate", TestCertificates.CreateWithEcdsaKey()).Build();

        var exception = await Assert.ThrowsAsync<OptionsValidationException>(() => ValidateOnStartAsync(application));

        Assert.Contains(InvalidDataProtectionCertificateError, exception.Failures);
    }

    [Fact]
    public async Task AddApi_DataProtectionCertificateWithPassword_FailsStartupValidation()
    {
        await using var application = CreateStartableApiBuilder("DataProtection:Certificate", TestCertificates.CreateWithRsaKey("password"))
            .Build();

        var exception = await Assert.ThrowsAsync<OptionsValidationException>(() => ValidateOnStartAsync(application));

        Assert.Contains(InvalidDataProtectionCertificateError, exception.Failures);
    }

    private static async Task<int> ReadMaxPoolSizeAsync(WebApplication application)
    {
        await using var scope = application.Services.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        return new NpgsqlConnectionStringBuilder(context.Database.GetDbConnection().ConnectionString).MaxPoolSize;
    }

    private static async Task ValidateOnStartAsync(WebApplication application)
    {
        foreach (var startupValidator in application.Services.GetServices<IAsyncStartupValidator>())
        {
            await startupValidator.ValidateAsync(TestContext.Current.CancellationToken);
        }
    }

    private static WebApplicationBuilder CreateApiBuilder(IReadOnlyDictionary<string, string?>? configuration = null)
    {
        var builder = WebApplication.CreateBuilder(new WebApplicationOptions { EnvironmentName = Environments.Production });
        builder.Configuration.AddInMemoryCollection(
            new Dictionary<string, string?>
            {
                ["ConnectionStrings:murmli"] = "Host=localhost;Database=murmli;Username=postgres;Password=postgres",
            }
        );
        builder.Configuration.AddInMemoryCollection(configuration);
        builder.AddApi();
        return builder;
    }

    private static WebApplicationBuilder CreateStartableApiBuilder(string overriddenKey, string? overriddenValue) =>
        CreateApiBuilder(new Dictionary<string, string?>(ApiHost.RequiredConfiguration) { [overriddenKey] = overriddenValue });

    private static WebApplicationBuilder CreateSyncTestApiBuilder(IReadOnlyDictionary<string, string?>? configuration = null)
    {
        var builder = CreateApiBuilder(configuration);
        builder.Services.ConfigureDbContext<MurmliDbContext>(options =>
            options.ReplaceService<IModelCustomizer, SyncTestModelCustomizer>()
        );
        return builder;
    }

    private static void AddBrokenRegistration(WebApplicationBuilder builder, string scenario)
    {
        switch (scenario)
        {
            case "rootInPersonalScope":
                builder.Services.AddSyncDataType<PersonalRootNoteType>();
                break;
            case "sharedKindWithoutRoot":
                builder.Services.AddSyncDataType<TestCardType>();
                break;
            case "sharedKindWithTwoRoots":
                builder.Services.AddSyncDataType<TestBoardType>().AddSyncDataType<SecondRootBoardType>().AddSyncDataType<TestCardType>();
                break;
            case "fillTypeMismatch":
                builder.Services.AddSyncDataType<MisfilledNoteType>();
                break;
            case "commandTimeFillTypeMismatch":
                builder.Services.AddSyncDataType<TestBoardType>().AddSyncDataType<MisfilledTimeCardType>();
                break;
            case "commandTimeOnApplyFillTypeMismatch":
                builder.Services.AddSyncDataType<TestBoardType>().AddSyncDataType<MisfilledChangeTimeCardType>();
                break;
            case "memberReferenceOnDeviceField":
                builder.Services.AddSyncDataType<TestBoardType>().AddSyncDataType<DeviceReferenceCardType>();
                break;
            case "memberReferenceForeignKeyWithoutField":
                builder.Services.AddSyncDataType<TestBoardType>().AddSyncDataType<UndeclaredReferenceCardType>();
                break;
            case "createOnlyKeyWithoutRequiredOnCreate":
                builder.Services.AddSyncDataType<TestBoardType>().AddSyncDataType<OptionalCreateOnlyKeyCardType>();
                break;
            case "emptyRejectingPatternWithoutRequiredOnCreate":
                builder.Services.AddSyncDataType<TestBoardType>().AddSyncDataType<OptionalPatternTextCardType>();
                break;
            case "timestampServerFieldWithoutFill":
                builder.Services.AddSyncDataType<TestBoardType>().AddSyncDataType<UnfilledCreatedAtCardType>();
                break;
            case "ownedScopeLimitOnNonRoot":
            case "ownedScopeLimitBelowOne":
            case "memberLimitOnNonRoot":
            case "memberLimitBelowTwo":
                builder.Services.AddSyncDataType<TestNoteType>().AddSyncDataType<TestBoardType>().AddSyncDataType<TestCardType>();
                break;
            case "rootWithoutScopeLabel":
                builder.Services.AddSyncDataType<SecondRootBoardType>();
                break;
            case "scopeRootBelowOne":
                builder.Services.AddSyncDataType<ZeroRootBoardType>();
                break;
            case "singletonScopeRoot":
                builder.Services.AddSyncDataType<RootPreferenceType>();
                break;
            case "recordLimitOnSingleton":
                builder.Services.AddSyncDataType<TestPreferenceType>();
                break;
            case "createRoleBelowSetFieldsRole":
                builder.Services.AddSyncDataType<TestBoardType>().AddSyncDataType<LowerCreateRoleCardType>();
                break;
            case "serverWrittenTypeWithFieldGroup":
                builder.Services.AddSyncDataType<GroupedServerWrittenPreferenceType>();
                break;
            case "serverWrittenTypeWithoutServerField":
                builder.Services.AddSyncDataType<FieldlessServerWrittenPreferenceType>();
                break;
            case "withoutAccountNameContributor":
                builder.Services.RemoveAll<ISyncAccountNameContributor>();
                break;
            case "twoAccountNameContributors":
                builder.Services.AddSyncAccountNameContributor<SecondAccountNameContributor>();
                break;
            case "withoutAccountAccessSource":
                builder.Services.RemoveAll<ISyncAccountAccessSource>();
                break;
            default:
                throw new ArgumentOutOfRangeException(nameof(scenario), scenario, "The scenario names no broken registration.");
        }
    }

    private static Dictionary<string, string?>? BrokenConfigurationOf(string scenario) =>
        scenario switch
        {
            "ownedScopeLimitOnNonRoot" => new() { ["Sync:DataTypes:testNote:MaxOwnedScopesPerAccount"] = "1" },
            "ownedScopeLimitBelowOne" => new() { ["Sync:DataTypes:testBoard:MaxOwnedScopesPerAccount"] = "0" },
            "memberLimitOnNonRoot" => new() { ["Sync:DataTypes:testNote:MaxMembersPerScope"] = "2" },
            "memberLimitBelowTwo" => new() { ["Sync:DataTypes:testBoard:MaxMembersPerScope"] = "1" },
            "recordLimitOnSingleton" => new() { ["Sync:DataTypes:testPreference:MaxRecordsPerScope"] = "1" },
            _ => null,
        };

    private static async Task<HttpResponseMessage> SendAsync(ApiHost api, string path, string token)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, path);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return await api.HttpClient.SendAsync(request, TestContext.Current.CancellationToken);
    }
}
