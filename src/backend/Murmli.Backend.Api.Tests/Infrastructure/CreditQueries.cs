using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class CreditQueries
{
    public static async Task<StoredCredits> ReadAsync(ApiHost api, Guid accountId)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var credits = await api.QueryDatabaseAsync(async context => new StoredCredits(
            await context.Set<CreditBalance>().CountAsync(balance => balance.AccountId == accountId, cancellationToken),
            await context
                .Set<CreditLot>()
                .AsNoTracking()
                .Where(lot => lot.AccountId == accountId)
                .OrderBy(lot => lot.Amount)
                .ToListAsync(cancellationToken),
            await context
                .Set<CreditBooking>()
                .AsNoTracking()
                .Where(booking => booking.AccountId == accountId)
                .OrderBy(booking => booking.OperationId)
                .ToListAsync(cancellationToken),
            await context
                .Set<CreditBookingLot>()
                .AsNoTracking()
                .Where(bookingLot => context.Set<CreditBooking>().Any(booking => booking.Id == bookingLot.BookingId && booking.AccountId == accountId))
                .ToListAsync(cancellationToken),
            await context
                .Set<CreditCorrection>()
                .AsNoTracking()
                .Where(correction => context.Set<CreditBooking>().Any(booking => booking.Id == correction.BookingId && booking.AccountId == accountId))
                .ToListAsync(cancellationToken)
        ));
        AssertBookingsExplainLots(credits);
        return credits;
    }

    private static void AssertBookingsExplainLots(StoredCredits credits)
    {
        Assert.All(
            credits.Lots,
            lot => Assert.Equal(lot.Remaining, credits.BookingLots.Where(bookingLot => bookingLot.LotId == lot.Id).Sum(bookingLot => bookingLot.Amount))
        );
        Assert.All(
            credits.Bookings,
            booking =>
                Assert.Equal(
                    booking.Amount,
                    credits.BookingLots.Where(bookingLot => bookingLot.BookingId == booking.Id).Sum(bookingLot => bookingLot.Amount)
                )
        );
        Assert.All(
            credits.Bookings.Where(booking => booking.Kind == CreditBookingKind.Reversal),
            reversal =>
                Assert.Contains(
                    credits.Bookings,
                    debit =>
                        reversal.OperationId == $"reversal:{debit.Id}"
                        && (reversal.Amount, reversal.ActionKind) == (-debit.Amount, debit.ActionKind)
                )
        );
        Assert.Equal(
            credits.Bookings.Where(booking => booking.Kind == CreditBookingKind.Correction).Select(booking => booking.Id).Order(),
            credits.Corrections.Select(correction => correction.BookingId).Order()
        );
        Assert.All(credits.BookingLots, bookingLot => Assert.NotEqual(0, bookingLot.Amount));
        Assert.All(credits.Lots.Where(lot => lot.ExpiredAt is not null), lot => Assert.Equal(0, lot.Remaining));
    }
}
