namespace Murmli.Backend.Api.Admin;

// The cost is in US dollars, leaves out answers without a price and is null if there are answers but none has one
public sealed record AiUsageSumResponse(long Answers, long InputTokens, long OutputTokens, decimal? Cost, bool IsCostComplete);
