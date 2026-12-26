using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Billing;

internal sealed class CreditCorrectionConfiguration : IEntityTypeConfiguration<CreditCorrection>
{
    public void Configure(EntityTypeBuilder<CreditCorrection> builder)
    {
        builder.ToTable("corrections", BillingSchema.Name);
        builder.HasKey(correction => correction.BookingId).HasName("pk_corrections");
        builder.HasIndex(correction => correction.AuthorAccountId).HasDatabaseName("ix_corrections_author_account_id");

        builder.Property(correction => correction.BookingId).HasColumnName("booking_id").ValueGeneratedNever();
        builder.Property(correction => correction.Reason).HasColumnName("reason");
        builder.Property(correction => correction.AuthorAccountId).HasColumnName("author_account_id");

        builder
            .HasOne<CreditBooking>()
            .WithOne()
            .HasForeignKey<CreditCorrection>(correction => correction.BookingId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_corrections_bookings_booking_id");
        builder
            .HasOne<CreditBalance>()
            .WithMany()
            .HasForeignKey(correction => correction.AuthorAccountId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName("fk_corrections_balances_author_account_id");
    }
}
