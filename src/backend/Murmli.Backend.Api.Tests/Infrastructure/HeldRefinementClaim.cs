using System.Data.Common;
using Microsoft.EntityFrameworkCore.Diagnostics;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class HeldRefinementClaim : DbCommandInterceptor
{
    private static readonly TimeSpan ClaimTimeout = TimeSpan.FromSeconds(10);

    private readonly TaskCompletionSource claimed = new(TaskCreationOptions.RunContinuationsAsynchronously);

    private readonly TaskCompletionSource released = new(TaskCreationOptions.RunContinuationsAsynchronously);

    public Task WaitForClaimAsync() => claimed.Task.WaitAsync(ClaimTimeout, TestContext.Current.CancellationToken);

    public void Release() => released.SetResult();

    public override async ValueTask<InterceptionResult> DataReaderClosingAsync(
        DbCommand command,
        DataReaderClosingEventData eventData,
        InterceptionResult result
    )
    {
        if (eventData.ReadCount > 0 && command.CommandText.StartsWith("UPDATE ai.item_refinements", StringComparison.Ordinal))
        {
            // The claim is committed only once its reader is closed
            await eventData.DataReader.CloseAsync();
            claimed.TrySetResult();
            await released.Task;
        }

        return result;
    }
}
