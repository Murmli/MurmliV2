using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Options;

namespace Murmli.Backend.Api.Admin;

internal sealed class AdminOptionsValidator(IHostEnvironment environment) : IValidateOptions<AdminOptions>
{
    public ValidateOptionsResult Validate(string? name, AdminOptions options) =>
        options.LocalTestUserId is null || environment.IsDevelopment()
            ? ValidateOptionsResult.Success
            : ValidateOptionsResult.Fail(
                $"{AdminOptions.SectionName}:LocalTestUserId grants admin access and must only be set in the environment {Environments.Development}."
            );
}
