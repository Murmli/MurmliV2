using Microsoft.Extensions.Options;

namespace Murmli.Backend.Api.Sharing;

internal sealed class SharingOptionsValidator : IValidateOptions<SharingOptions>
{
    public ValidateOptionsResult Validate(string? name, SharingOptions options) =>
        // A missing address is reported by [Required]
        options.InvitationLinkBaseAddress is not { } address
        || (
            address.IsAbsoluteUri
            && address.Scheme == Uri.UriSchemeHttps
            && address.AbsolutePath == "/"
            && address.Query.Length == 0
            && address.Fragment.Length == 0
        )
            ? ValidateOptionsResult.Success
            : ValidateOptionsResult.Fail(
                $"{SharingOptions.SectionName}:InvitationLinkBaseAddress must be an absolute https address with the path / and without query or fragment."
            );
}
