namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed record TestAccountAccess(bool MayWrite, bool MayShare, bool MayTakeOverOwnership, string Reason = "test")
{
    public static TestAccountAccess Everything { get; } = new(MayWrite: true, MayShare: true, MayTakeOverOwnership: true);
}
