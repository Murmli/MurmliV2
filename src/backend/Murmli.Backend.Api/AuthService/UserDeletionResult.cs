namespace Murmli.Backend.Api.AuthService;

internal enum UserDeletionResult
{
    Failed,
    Deleted,
    DeletedWithoutAppleRevocation,
}
