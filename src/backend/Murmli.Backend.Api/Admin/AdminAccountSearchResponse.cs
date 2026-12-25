namespace Murmli.Backend.Api.Admin;

public sealed record AdminAccountSearchResponse(IReadOnlyList<AdminAccountResponse> Accounts, bool HasMore);
