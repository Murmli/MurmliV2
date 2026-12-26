namespace Murmli.Backend.Api.Users;

internal sealed record AccountFeature(Guid AccountId, bool IsBeingDeleted, bool HasAdminAccess);
