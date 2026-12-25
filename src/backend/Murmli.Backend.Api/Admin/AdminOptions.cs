using System.ComponentModel.DataAnnotations;

namespace Murmli.Backend.Api.Admin;

internal sealed class AdminOptions
{
    public const string SectionName = "Admin";

    [Required]
    public string? Origin { get; set; }

    public string? LocalTestUserId { get; set; }
}
