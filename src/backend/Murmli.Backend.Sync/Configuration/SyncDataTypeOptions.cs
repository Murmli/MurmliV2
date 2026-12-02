namespace Murmli.Backend.Sync.Configuration;

public sealed class SyncDataTypeOptions
{
    public int? MaxRecordsPerScope { get; set; }

    public int? MaxOwnedScopesPerAccount { get; set; }

    public int? MaxMembersPerScope { get; set; }
}
