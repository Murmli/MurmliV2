using System.ComponentModel.DataAnnotations;

namespace Murmli.Backend.Ai.Providers;

internal sealed class AnthropicOptions
{
    public const string SectionName = "Anthropic";

    public const string HttpClientName = "Anthropic";

    // Only start values: the keys for a database that never held any, the model for each action without one.
    // Null, "" and "none" mean there are none: Aspire and Container Apps cannot pass an empty secret
    public string? Model { get; set; }

    [RegularExpression(@"\s*[!#-+.-~-]+\s*(,\s*[!#-+.-~-]+\s*)*", ErrorMessage = "Anthropic:ApiKeys must contain API keys separated by commas.")]
    public string? ApiKeys { get; set; }

    public bool RecordsContent { get; set; }
}
