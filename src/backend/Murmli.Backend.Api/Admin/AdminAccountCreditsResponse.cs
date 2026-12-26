namespace Murmli.Backend.Api.Admin;

public sealed record AdminAccountCreditsResponse(AdminAccountResponse Account, IReadOnlyList<AdminCreditCorrectionResponse> Corrections);
