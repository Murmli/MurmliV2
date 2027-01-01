using Microsoft.AspNetCore.Http;
using Murmli.Backend.Data.Apps;

namespace Murmli.Backend.Api.Apps;

internal sealed record AppRelease(AppPlatform Platform, AppVersion Version)
{
    public const string PlatformHeader = "Murmli-App-Platform";

    public const string VersionHeader = "Murmli-App-Version";

    // Null if the request names no release or none that can be read
    public static AppRelease? Find(IHeaderDictionary headers) =>
        AppPlatform.TryGet(headers[PlatformHeader].ToString(), out var platform) && AppVersion.Find(headers[VersionHeader].ToString()) is { } version
            ? new AppRelease(platform, version)
            : null;
}
