namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed record LiveNotification(string Kind, Guid? OriginAccountId, Guid? OriginDeviceId, IReadOnlyList<Guid> AccountIds)
{
    public const string NudgeKind = "nudge";

    public const string AccountGoneKind = "gone";

    public const string ProbeKind = "probe";

    public static bool IsProbe(string payload) => payload.Split(' ') is [ProbeKind, _, _];

    public static LiveNotification Parse(string payload) =>
        payload.Split(' ') switch
        {
            [NudgeKind, var originAccountId, var originDeviceId, .. var accountIds] when accountIds.Length > 0 => new LiveNotification(
                NudgeKind,
                ParseOptionalId(originAccountId),
                ParseOptionalId(originDeviceId),
                [.. accountIds.Select(ParseId)]
            ),
            [AccountGoneKind, var accountId] => new LiveNotification(AccountGoneKind, null, null, [ParseId(accountId)]),
            _ => throw new FormatException($"The live notification payload '{payload}' has an unknown format."),
        };

    private static Guid ParseId(string id) => Guid.ParseExact(id, "N");

    private static Guid? ParseOptionalId(string id) => id == "-" ? null : ParseId(id);
}
