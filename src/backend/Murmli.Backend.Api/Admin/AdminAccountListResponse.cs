namespace Murmli.Backend.Api.Admin;

public sealed record AdminAccountListResponse(IReadOnlyList<AdminAccountNameResponse> Accounts);
