using System.Text.Json.Nodes;

namespace Murmli.Backend.Api.Tests.Infrastructure.SyncSimulation;

internal sealed record SyncSimulationAiProviderRequest(string? Outcome, JsonArray? Articles);
