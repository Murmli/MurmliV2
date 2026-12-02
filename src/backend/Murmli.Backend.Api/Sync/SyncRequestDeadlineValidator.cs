using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Extensions;
using Murmli.Backend.Sync.Configuration;

namespace Murmli.Backend.Api.Sync;

internal sealed class SyncRequestDeadlineValidator : IValidateOptions<SyncOptions>
{
    public ValidateOptionsResult Validate(string? name, SyncOptions options) =>
        options.RequestDeadline < HostApplicationBuilderExtensions.ShutdownTimeout
            ? ValidateOptionsResult.Success
            : ValidateOptionsResult.Fail(
                $"{SyncOptions.SectionName}:RequestDeadline must be shorter than the API's shutdown timeout of {HostApplicationBuilderExtensions.ShutdownTimeout.TotalSeconds} seconds."
            );
}
