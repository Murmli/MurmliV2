namespace Murmli.Backend.Api.Admin;

public sealed record AdminCreditCorrectionRequest(Guid? AccountId, long? Amount, string? Reason);
