using Thinktecture;

namespace Murmli.Backend.Data.Apps;

[SmartEnum<string>]
public partial class AppPlatform
{
    public static readonly AppPlatform Android = new("android");

    public static readonly AppPlatform Ios = new("ios");
}
