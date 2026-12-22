namespace Murmli.Backend.Api.Credits;

public sealed record CreditsResponse(int Balance, string Origin, IReadOnlyList<CreditLotResponse> Lots, IReadOnlyList<ActionPriceResponse> Prices);
