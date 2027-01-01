namespace Murmli.Backend.Data.Identity;

public class AdminRoleChange : AccountChange
{
    public required bool IsGranted { get; init; }
}
