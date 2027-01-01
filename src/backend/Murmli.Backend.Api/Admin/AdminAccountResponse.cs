namespace Murmli.Backend.Api.Admin;

public sealed record AdminAccountResponse(
    Guid AccountId,
    string? DisplayName,
    long CreatedAt,
    long Balance,
    bool IsPaidByOther,
    bool IsRefundLocked,
    bool IsLocked
);
