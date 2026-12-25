using System.Diagnostics;
using System.Globalization;

namespace Murmli.Backend.Billing.Settings;

public abstract class BillingSetting
{
    private protected BillingSetting(string name) => Name = name;

    public string Name { get; }

    internal BillingSettingKind Kind =>
        this switch
        {
            BillingSetting<int> => BillingSettingKind.Integer,
            BillingSetting<TimeSpan> => BillingSettingKind.Duration,
            BillingSetting<bool> => BillingSettingKind.Boolean,
            _ => throw new UnreachableException(),
        };

    internal abstract string MinimumText { get; }

    internal abstract string MaximumText { get; }

    internal abstract bool Accepts(string value);

    // Only for an accepted value, which may be written in several ways, such as "+5" or "TRUE"
    internal abstract string Normalize(string value);
}

public sealed class BillingSetting<T> : BillingSetting
    where T : struct, IParsable<T>, IComparable<T>
{
    internal BillingSetting(string name, T minimum, T maximum)
        : base(name)
    {
        Minimum = minimum;
        Maximum = maximum;
    }

    public T Minimum { get; }

    public T Maximum { get; }

    internal override string MinimumText => Format(Minimum);

    internal override string MaximumText => Format(Maximum);

    internal T Parse(string value) => T.Parse(value, CultureInfo.InvariantCulture);

    internal override bool Accepts(string value) =>
        T.TryParse(value, CultureInfo.InvariantCulture, out var parsed) && parsed.CompareTo(Minimum) >= 0 && parsed.CompareTo(Maximum) <= 0;

    internal override string Normalize(string value) => Format(Parse(value));

    // In lower case because .NET writes "True" where the defaults and JSON have "true"
    private static string Format(T value) => FormattableString.Invariant($"{value}").ToLowerInvariant();
}
