namespace Murmli.Backend.Api.Admin;

public sealed record AdminCreditCorrectionResponse(int Amount, string Reason, long BookedAt, string? AuthorDisplayName);
