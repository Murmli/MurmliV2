namespace Murmli.Backend.Api.AuthService;

internal sealed record AppleNotificationResult(AppleNotificationStatus Status, string? UserToDelete = null);
