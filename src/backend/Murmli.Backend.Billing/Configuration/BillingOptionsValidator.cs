using Microsoft.Extensions.Options;
using Murmli.Backend.Billing.Settings;

namespace Murmli.Backend.Billing.Configuration;

internal sealed class BillingOptionsValidator : IValidateOptions<BillingOptions>
{
    private const string DefaultsKey = $"{BillingOptions.SectionName}:{nameof(BillingOptions.Defaults)}";

    // The messages reach the log, so they never contain a value
    public ValidateOptionsResult Validate(string? name, BillingOptions options)
    {
        if (BillingDefaults.Parse(options.Defaults) is not { } defaults)
        {
            return ValidateOptionsResult.Fail($"{DefaultsKey} must be a JSON object that names each setting once.");
        }

        var errors = defaults
            .Where(entry => entry.Value is null)
            .Select(entry => entry.Key)
            .Union(
                BillingSettings
                    .GetAll(defaults.Keys)
                    .Where(setting => defaults.GetValueOrDefault(setting.Name) is not { } value || !setting.Accepts(value))
                    .Select(setting => setting.Name)
            )
            .Select(settingName => $"{DefaultsKey} must contain a valid value for {settingName}.")
            .ToList();
        return errors.Count == 0 ? ValidateOptionsResult.Success : ValidateOptionsResult.Fail(errors);
    }
}
