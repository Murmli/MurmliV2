namespace Murmli.Backend.Api.Admin;

public sealed record AiUsageSumResponse(long Answers, long InputTokens, long OutputTokens);
