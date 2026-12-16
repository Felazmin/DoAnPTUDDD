using Microsoft.EntityFrameworkCore;

namespace SportMatchAPI.Data;

public static class VenueWrites
{
    // All reservation, block and configuration writes serialize on the same venue.
    // A transaction must be active, so the lock is released on commit/rollback.
    public static async Task LockAsync(SportMatchDbContext db, string id, CancellationToken ct)
    {
        await db.Database.ExecuteSqlInterpolatedAsync($"DECLARE @r int; EXEC @r = sys.sp_getapplock @Resource={"SportMatch:venue:" + id}, @LockMode='Exclusive', @LockOwner='Transaction', @LockTimeout=10000; IF @r < 0 THROW 51001, 'Venue is busy. Retry the request.', 1;", ct);
    }
    public static int Rate(Court court, IEnumerable<PriceBand> bands, DateOnly date, int hour)
    {
        var weekday = date.DayOfWeek == DayOfWeek.Sunday ? 7 : (int)date.DayOfWeek;
        return bands.SingleOrDefault(b => b.CourtId == court.Id && b.Weekday == weekday &&
            b.FromDate <= date && b.ToDate >= date && b.FromHour <= hour && hour < b.ToHour)?.Price ?? court.PricePerHour;
    }
}
