using System.Globalization;

namespace Murmli.Backend.Billing.Settings;

public abstract class BillingSetting
{
    private protected BillingSetting(string name) => Name = name;

    public string Name { get; }

    internal abstract bool Accepts(string value);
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

    internal T Parse(string value) => T.Parse(value, CultureInfo.InvariantCulture);

    internal override bool Accepts(string value) =>
        T.TryParse(value, CultureInfo.InvariantCulture, out var parsed) && parsed.CompareTo(Minimum) >= 0 && parsed.CompareTo(Maximum) <= 0;
}
