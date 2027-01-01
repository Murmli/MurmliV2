namespace Murmli.Backend.Api.Admin;

public sealed record AdminRoleChangeRequest(Guid? AccountId, bool? IsGranted);
