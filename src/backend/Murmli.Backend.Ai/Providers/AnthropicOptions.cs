using System.ComponentModel.DataAnnotations;

namespace Murmli.Backend.Ai.Providers;

internal sealed class AnthropicOptions
{
    public const string SectionName = "Anthropic";

    public const string HttpClientName = "Anthropic";

    [Required]
    public string? Model { get; set; }

    // Only start values for an empty database. Null, "" and "none" mean there are none: Aspire and Container Apps cannot pass an empty secret
    [RegularExpression(@"\s*[!#-+.-~-]+\s*(,\s*[!#-+.-~-]+\s*)*", ErrorMessage = "Anthropic:ApiKeys must contain API keys separated by commas.")]
    public string? ApiKeys { get; set; }

    public bool RecordsContent { get; set; }
}
