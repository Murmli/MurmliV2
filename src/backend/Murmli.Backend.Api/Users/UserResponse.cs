namespace Murmli.Backend.Api.Users;

public sealed record UserResponse(Guid Id, string DisplayName, bool DisplayNameConfirmed);
