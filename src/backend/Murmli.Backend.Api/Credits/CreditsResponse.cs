namespace Murmli.Backend.Api.Credits;

public sealed record CreditsResponse(
    int Balance,
    string Origin,
    IReadOnlyList<CreditLotResponse> Lots,
    CreditPeriodResponse? Period,
    IReadOnlyList<ActionPriceResponse> Prices
);
