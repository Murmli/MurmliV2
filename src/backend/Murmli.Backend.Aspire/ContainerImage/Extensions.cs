namespace Murmli.Backend.Aspire.ContainerImage;

public static class Extensions
{
    public static IResourceBuilder<T> WithContainerImageTag<T>(this IResourceBuilder<T> resource)
        where T : IComputeResource
    {
        var tag = resource.ApplicationBuilder.Configuration["ContainerImage:Tag"];
        if (string.IsNullOrEmpty(tag))
        {
            // Any push options callback replaces Aspire's unique default deploy tag with latest
            return resource;
        }

#pragma warning disable ASPIREPIPELINES003
        return resource.WithRemoteImageTag(tag);
#pragma warning restore ASPIREPIPELINES003
    }
}
