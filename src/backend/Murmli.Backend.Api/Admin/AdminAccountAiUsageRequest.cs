namespace Murmli.Backend.Api.Admin;

public sealed record AdminAccountAiUsageRequest(Guid? AccountId, DateOnly? From, DateOnly? To);
