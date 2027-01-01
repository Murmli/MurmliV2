namespace Murmli.Backend.Data.Identity;

public abstract class LockChange : AccountChange
{
    public required bool IsLocked { get; init; }

    public required string Reason { get; init; }
}
