using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Billing;

internal sealed class RevenueCatEventConfiguration : IEntityTypeConfiguration<RevenueCatEvent>
{
    public void Configure(EntityTypeBuilder<RevenueCatEvent> builder)
    {
        builder.ToTable("revenuecat_events", BillingSchema.Name);
        builder.HasKey(revenueCatEvent => revenueCatEvent.Id).HasName("pk_revenuecat_events");
        builder.HasIndex(revenueCatEvent => revenueCatEvent.EventId).IsUnique().HasDatabaseName("ux_revenuecat_events_event_id");

        builder.Property(revenueCatEvent => revenueCatEvent.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(revenueCatEvent => revenueCatEvent.EventId).HasColumnName("event_id");
        builder.Property(revenueCatEvent => revenueCatEvent.Body).HasColumnName("body");
        builder.Property(revenueCatEvent => revenueCatEvent.ReceivedAt).HasColumnName("received_at");
        builder.Property(revenueCatEvent => revenueCatEvent.NextAttemptAt).HasColumnName("next_attempt_at");
    }
}
