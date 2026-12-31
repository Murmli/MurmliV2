namespace Murmli.Backend.Api.Admin;

internal enum AdminAccountChangeResult
{
    Stored,
    OwnAccount,
    AuthorGone,
    AccountMissing,
    Conflict,
    AccountHasAdminRole,
    AccountLocked,
}
