using Microsoft.EntityFrameworkCore.Metadata;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Accounts;
using Murmli.Backend.Sync.DataTypes;

namespace Murmli.Backend.Sync.Configuration;

internal sealed class SyncConfigurationValidator(
    IEnumerable<SyncDataType> dataTypes,
    IServiceScopeFactory scopeFactory,
    IServiceProviderIsService registrations
) : IValidateOptions<SyncOptions>
{
    private static readonly TimeSpan MaximumLiveDuration = TimeSpan.FromMinutes(29);

    public ValidateOptionsResult Validate(string? name, SyncOptions options)
    {
        using var scope = scopeFactory.CreateScope();
        var model = scope.ServiceProvider.GetRequiredService<MurmliDbContext>().Model;
        var errors = new List<string>();
        var dataTypeNames = new HashSet<string>(StringComparer.Ordinal);
        var definitions = new List<SyncDataTypeDefinition>();
        foreach (var dataType in dataTypes)
        {
            try
            {
                definitions.Add(dataType.Definition);
                ValidateDataType(dataType, model, dataTypeNames, errors);
            }
            catch (Exception exception)
            {
                errors.Add($"The data type {dataType.GetType().FullName} could not be built or validated ({exception.GetType().Name}).");
            }
        }

        ValidateScopeRoots(definitions, errors);
        var nameContributorCount = scope.ServiceProvider.GetServices<ISyncAccountNameContributor>().Count();
        if (nameContributorCount != 1)
        {
            errors.Add(
                $"Exactly one {nameof(ISyncAccountNameContributor)} must be registered with AddSyncAccountNameContributor, but {nameContributorCount} are."
            );
        }

        // Not resolved: building the source would run its own options validation inside this one
        if (!registrations.IsService(typeof(ISyncAccountAccessSource)))
        {
            errors.Add($"One {nameof(ISyncAccountAccessSource)} must be registered with AddSyncAccountAccessSource.");
        }

        foreach (var (dataTypeName, dataTypeOptions) in options.DataTypes)
        {
            if (!dataTypeNames.Contains(dataTypeName))
            {
                errors.Add($"{SyncOptions.SectionName}:DataTypes:{dataTypeName} names no registered data type.");
            }
            else if (!definitions.Any(definition => definition.Name == dataTypeName && definition.MaximumOwnedScopesPerAccount is not null))
            {
                if (dataTypeOptions is { MaxOwnedScopesPerAccount: not null })
                {
                    errors.Add($"{SyncOptions.SectionName}:DataTypes:{dataTypeName}:MaxOwnedScopesPerAccount applies only to scope root types.");
                }

                if (dataTypeOptions is { MaxMembersPerScope: not null })
                {
                    errors.Add($"{SyncOptions.SectionName}:DataTypes:{dataTypeName}:MaxMembersPerScope applies only to scope root types.");
                }
            }

            if (
                dataTypeOptions is { MaxRecordsPerScope: not null }
                && definitions.Any(definition => definition.Name == dataTypeName && definition.IsScopeSingleton)
            )
            {
                errors.Add($"{SyncOptions.SectionName}:DataTypes:{dataTypeName}:MaxRecordsPerScope does not apply to singleton types.");
            }

            if (dataTypeOptions is { MaxRecordsPerScope: < 1 })
            {
                errors.Add($"{SyncOptions.SectionName}:DataTypes:{dataTypeName}:MaxRecordsPerScope must be at least 1.");
            }

            if (dataTypeOptions is { MaxOwnedScopesPerAccount: < 1 })
            {
                errors.Add($"{SyncOptions.SectionName}:DataTypes:{dataTypeName}:MaxOwnedScopesPerAccount must be at least 1.");
            }

            if (dataTypeOptions is { MaxMembersPerScope: < 2 })
            {
                errors.Add($"{SyncOptions.SectionName}:DataTypes:{dataTypeName}:MaxMembersPerScope must be at least 2.");
            }
        }

        if (options.Cleanup.SafetyMargin < options.ClockAheadTolerance + options.RequestDeadline)
        {
            errors.Add(
                $"{SyncOptions.SectionName}:Cleanup:SafetyMargin must be at least {SyncOptions.SectionName}:ClockAheadTolerance plus {SyncOptions.SectionName}:RequestDeadline."
            );
        }

        if (options.RateLimits.AccountCommandsPerHour < options.MaxCommandsPerRequest)
        {
            errors.Add(
                $"{SyncOptions.SectionName}:RateLimits:AccountCommandsPerHour must be at least {SyncOptions.SectionName}:MaxCommandsPerRequest."
            );
        }

        if (options.Live.MaxDuration + options.Live.MaxDurationSpread > MaximumLiveDuration)
        {
            errors.Add(
                $"{SyncOptions.SectionName}:Live:MaxDuration plus {SyncOptions.SectionName}:Live:MaxDurationSpread must be at most {MaximumLiveDuration}."
            );
        }

        if (options.Live.SelfCheckTimeout > options.Live.SelfCheckInterval)
        {
            errors.Add($"{SyncOptions.SectionName}:Live:SelfCheckTimeout must be at most {SyncOptions.SectionName}:Live:SelfCheckInterval.");
        }

        return errors.Count == 0 ? ValidateOptionsResult.Success : ValidateOptionsResult.Fail(errors);
    }

    private static void ValidateDataType(SyncDataType dataType, IModel model, HashSet<string> dataTypeNames, List<string> errors)
    {
        var definition = dataType.Definition;
        if (string.IsNullOrEmpty(definition.Name))
        {
            errors.Add($"The data type {dataType.GetType().FullName} must call Named with a non-empty name.");
        }
        else if (!dataTypeNames.Add(definition.Name))
        {
            errors.Add($"The data type name '{definition.Name}' is registered more than once.");
        }

        if (string.IsNullOrEmpty(definition.ScopeKind))
        {
            errors.Add($"The data type {dataType.GetType().FullName} must call Named with a non-empty scope kind.");
        }

        errors.AddRange(dataType.Validate(model));
    }

    private static void ValidateScopeRoots(List<SyncDataTypeDefinition> definitions, List<string> errors)
    {
        foreach (
            var kind in definitions
                .Where(definition => !string.IsNullOrEmpty(definition.ScopeKind))
                .GroupBy(definition => definition.ScopeKind, StringComparer.Ordinal)
        )
        {
            var rootNames = kind
                .Where(definition => definition.MaximumOwnedScopesPerAccount is not null)
                .Select(definition => definition.Name)
                .ToList();
            if (kind.Key == SyncScope.PersonalKind)
            {
                errors.AddRange(
                    rootNames.Select(rootName => $"The data type '{rootName}' is a scope root of the scope kind '{SyncScope.PersonalKind}', which has no roots.")
                );
            }
            else if (rootNames.Count == 0)
            {
                errors.Add($"The scope kind '{kind.Key}' has no scope root type.");
            }
            else if (rootNames.Count > 1)
            {
                errors.Add(
                    $"The scope kind '{kind.Key}' has more than one scope root type: {string.Join(", ", rootNames.Select(rootName => $"'{rootName}'"))}."
                );
            }
        }
    }
}
