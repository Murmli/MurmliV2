namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class LiveSteps
{
    // The listener handles notifications one by one in commit order: once the witness is nudged, every earlier nudge has been handled
    public static async Task WaitForEarlierNudgesAsync(ApiHost api)
    {
        var witness = await SyncTestDevice.SignInAsync(api);
        await using var stream = await witness.OpenLiveAsync();
        await stream.ReadEventAsync("connected");
        var writer = witness.OtherDevice();
        await writer.ApplyAllAsync(writer.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "witness"));
        await stream.ReadEventAsync("changed");
    }
}
