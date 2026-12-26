using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed record StoredCredits(
    int BalanceRowCount,
    IReadOnlyList<CreditLot> Lots,
    IReadOnlyList<CreditBooking> Bookings,
    IReadOnlyList<CreditBookingLot> BookingLots,
    IReadOnlyList<CreditCorrection> Corrections
)
{
    // Tests tell lots apart by their granted amount
    public IEnumerable<(int Amount, int Remaining)> Rests => Lots.Select(lot => (lot.Amount, lot.Remaining));

    public CreditLot GetLot(int amount) => Assert.Single(Lots, lot => lot.Amount == amount);

    public CreditBooking GetBooking(string operationIdOrOrderName) =>
        Assert.Single(
            Bookings,
            booking => booking.OperationId == operationIdOrOrderName || booking.Id == CreditSteps.GetOrderId(booking.AccountId, operationIdOrOrderName)
        );

    public CreditBooking GetReversal(string orderName) => GetBooking($"reversal:{GetBooking(orderName).Id}");

    public IEnumerable<(int LotAmount, int Change)> GetChanges(string operationIdOrOrderName) => GetChanges(GetBooking(operationIdOrOrderName));

    public IEnumerable<(int LotAmount, int Change)> GetChanges(CreditBooking booking)
    {
        return Lots.Join(
            BookingLots.Where(bookingLot => bookingLot.BookingId == booking.Id),
            lot => lot.Id,
            bookingLot => bookingLot.LotId,
            (lot, bookingLot) => (lot.Amount, bookingLot.Amount)
        );
    }
}
