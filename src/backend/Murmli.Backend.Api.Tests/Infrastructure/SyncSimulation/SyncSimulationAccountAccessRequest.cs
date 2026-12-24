namespace Murmli.Backend.Api.Tests.Infrastructure.SyncSimulation;

internal sealed record SyncSimulationAccountAccessRequest(string? Subject, bool? MayWrite, bool? MayShare, bool? MayTakeOverOwnership);
