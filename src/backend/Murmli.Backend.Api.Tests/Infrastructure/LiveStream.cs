using System.Net;
using System.Net.Http.Headers;
using System.Threading.Channels;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class LiveStream : IAsyncDisposable
{
    public const string Path = "/v1/sync/live";

    public const string DeviceIdHeader = "Murmli-Device-Id";

    private static readonly TimeSpan DefaultTimeout = TimeSpan.FromSeconds(10);

    private readonly HttpClient? ownHttpClient;

    private readonly Channel<LiveStreamItem> items = Channel.CreateUnbounded<LiveStreamItem>();

    private readonly CancellationTokenSource stopping = new();

    private LiveStream(HttpResponseMessage response, HttpClient? ownHttpClient)
    {
        Response = response;
        this.ownHttpClient = ownHttpClient;
        Completion = PumpAsync();
    }

    public HttpResponseMessage Response { get; }

    // Completes when the server ends the stream; reads with a timeout go to the channel and never cancel the socket read
    public Task Completion { get; }

    public static async Task<HttpResponseMessage> SendAsync(
        HttpClient httpClient,
        string? token,
        string? deviceIdHeader,
        string? acceptEncoding = null
    )
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, Path);
        if (token is not null)
        {
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        }

        if (deviceIdHeader is not null)
        {
            request.Headers.TryAddWithoutValidation(DeviceIdHeader, deviceIdHeader);
        }

        if (acceptEncoding is not null)
        {
            request.Headers.TryAddWithoutValidation("Accept-Encoding", acceptEncoding);
        }

        return await httpClient.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, TestContext.Current.CancellationToken);
    }

    public static async Task<LiveStream> OpenAsync(
        HttpClient httpClient,
        string authUserId,
        Guid deviceId,
        bool ownHttpClient = false,
        string? acceptEncoding = null
    )
    {
        var client = ownHttpClient ? new HttpClient { BaseAddress = httpClient.BaseAddress } : httpClient;
        try
        {
            var response = await SendAsync(client, TestTokens.Create(authUserId), deviceId.ToString(), acceptEncoding);
            if (response.StatusCode != HttpStatusCode.OK)
            {
                var body = await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken);
                response.Dispose();
                Assert.Fail($"The live connection answered {(int)response.StatusCode}: {body}");
            }

            return new LiveStream(response, ownHttpClient ? client : null);
        }
        catch
        {
            if (ownHttpClient)
            {
                client.Dispose();
            }

            throw;
        }
    }

    public async Task<string> ReadEventAsync(string eventName, TimeSpan? timeout = null)
    {
        var item = await ReadAsync(timeout, skipComments: true);
        Assert.Equal(eventName, item.EventName);
        Assert.NotNull(item.Data);
        return item.Data;
    }

    public async Task<string> ReadCommentAsync(TimeSpan? timeout = null)
    {
        var item = await ReadAsync(timeout, skipComments: false);
        Assert.True(item.Comment is not null, $"The live connection sent the event {item.EventName} instead of a comment.");
        return item.Comment;
    }

    public async Task AssertNoEventAsync(TimeSpan wait)
    {
        using var waiting = CancellationTokenSource.CreateLinkedTokenSource(TestContext.Current.CancellationToken);
        waiting.CancelAfter(wait);
        try
        {
            while (true)
            {
                var item = await items.Reader.ReadAsync(waiting.Token);
                Assert.True(item.Comment is not null, $"The live connection sent the event {item.EventName} within {wait.TotalSeconds} seconds.");
            }
        }
        catch (OperationCanceledException) when (waiting.IsCancellationRequested && !TestContext.Current.CancellationToken.IsCancellationRequested) { }
        catch (ChannelClosedException)
        {
            Assert.Fail($"The live connection ended within {wait.TotalSeconds} seconds.");
            throw;
        }
    }

    public async Task<int> CountEventsAsync(string eventName, TimeSpan duration)
    {
        using var waiting = CancellationTokenSource.CreateLinkedTokenSource(TestContext.Current.CancellationToken);
        waiting.CancelAfter(duration);
        var count = 0;
        try
        {
            while (true)
            {
                var item = await items.Reader.ReadAsync(waiting.Token);
                if (item.Comment is null)
                {
                    Assert.Equal(eventName, item.EventName);
                    count++;
                }
            }
        }
        catch (OperationCanceledException) when (waiting.IsCancellationRequested && !TestContext.Current.CancellationToken.IsCancellationRequested)
        {
            return count;
        }
        catch (ChannelClosedException)
        {
            Assert.Fail($"The live connection ended within {duration.TotalSeconds} seconds.");
            throw;
        }
    }

    public async ValueTask DisposeAsync()
    {
        await stopping.CancelAsync();
        Response.Dispose();
        try
        {
            await Completion;
        }
        catch (Exception exception) when (exception is OperationCanceledException or IOException or HttpRequestException) { }
        finally
        {
            ownHttpClient?.Dispose();
            stopping.Dispose();
        }
    }

    private async Task<LiveStreamItem> ReadAsync(TimeSpan? timeout, bool skipComments)
    {
        var duration = timeout ?? DefaultTimeout;
        using var waiting = CancellationTokenSource.CreateLinkedTokenSource(TestContext.Current.CancellationToken);
        waiting.CancelAfter(duration);
        try
        {
            while (true)
            {
                var item = await items.Reader.ReadAsync(waiting.Token);
                if (!skipComments || item.Comment is null)
                {
                    return item;
                }
            }
        }
        catch (OperationCanceledException) when (waiting.IsCancellationRequested && !TestContext.Current.CancellationToken.IsCancellationRequested)
        {
            Assert.Fail($"The live connection sent nothing expected within {duration.TotalSeconds} seconds.");
            throw;
        }
        catch (ChannelClosedException)
        {
            Assert.Fail("The live connection ended before the expected item.");
            throw;
        }
    }

    private async Task PumpAsync()
    {
        try
        {
            await using var stream = await Response.Content.ReadAsStreamAsync(stopping.Token);
            using var reader = new StreamReader(stream);
            string? eventName = null;
            string? data = null;
            while (await reader.ReadLineAsync(stopping.Token) is { } line)
            {
                if (line.Length == 0)
                {
                    if (data is not null)
                    {
                        items.Writer.TryWrite(new LiveStreamItem(eventName ?? "message", data, Comment: null));
                    }

                    (eventName, data) = (null, null);
                }
                else if (line.StartsWith(':'))
                {
                    items.Writer.TryWrite(new LiveStreamItem(EventName: null, Data: null, line[1..].TrimStart(' ')));
                }
                else if (line.StartsWith("event:", StringComparison.Ordinal))
                {
                    eventName = line["event:".Length..].TrimStart(' ');
                }
                else if (line.StartsWith("data:", StringComparison.Ordinal))
                {
                    var value = line["data:".Length..].TrimStart(' ');
                    data = data is null ? value : $"{data}\n{value}";
                }
                else
                {
                    Assert.Fail($"The live connection sent an unexpected line: {line}");
                }
            }
        }
        finally
        {
            items.Writer.TryComplete();
        }
    }
}
