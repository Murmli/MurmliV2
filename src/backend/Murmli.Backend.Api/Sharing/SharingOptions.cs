using System.ComponentModel.DataAnnotations;
using Microsoft.Extensions.Options;

namespace Murmli.Backend.Api.Sharing;

internal sealed class SharingOptions
{
    public const string SectionName = "Sharing";

    [Required]
    public Uri? InvitationLinkBaseAddress { get; set; }

    [ValidateObjectMembers]
    public SharingRateLimitOptions RateLimits { get; set; } = new();
}
