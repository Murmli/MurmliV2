namespace Murmli.Backend.Api.Admin;

internal enum AiModelPriceChangeStatus
{
    Stored,
    PriceNotFound,
    PriceExists,
    Conflict,
    AccountGone,
}
