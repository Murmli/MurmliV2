namespace Murmli.Backend.Data.Ai;

public class AiModelPriceChange
{
    public required Guid Id { get; init; }

    public required string Model { get; init; }

    // Null once the account is deleted
    public Guid? AccountId { get; init; }

    public required DateTimeOffset ChangedAt { get; init; }

    // The old values are null if the change created the price, the new ones if it deleted it
    public DateOnly? OldValidFrom { get; init; }

    public decimal? OldInputPerMillionTokens { get; init; }

    public decimal? OldOutputPerMillionTokens { get; init; }

    public DateOnly? NewValidFrom { get; init; }

    public decimal? NewInputPerMillionTokens { get; init; }

    public decimal? NewOutputPerMillionTokens { get; init; }
}
