using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed record StoredCredits(
    int BalanceRowCount,
    IReadOnlyList<CreditLot> Lots,
    IReadOnlyList<CreditBooking> Bookings,
    IReadOnlyList<CreditBookingLot> BookingLots
)
{
    // Tests tell lots apart by their granted amount
    public IEnumerable<(int Amount, int Remaining)> Rests => Lots.Select(lot => (lot.Amount, lot.Remaining));

    public CreditLot GetLot(int amount) => Assert.Single(Lots, lot => lot.Amount == amount);

    public CreditBooking GetBooking(string operationId) => Assert.Single(Bookings, booking => booking.OperationId == operationId);

    public IEnumerable<(int LotAmount, int Change)> GetChanges(string operationId)
    {
        var bookingId = GetBooking(operationId).Id;
        return Lots.Join(
            BookingLots.Where(bookingLot => bookingLot.BookingId == bookingId),
            lot => lot.Id,
            bookingLot => bookingLot.LotId,
            (lot, bookingLot) => (lot.Amount, bookingLot.Amount)
        );
    }
}
