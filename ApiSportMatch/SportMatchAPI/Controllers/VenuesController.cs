using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;

namespace SportMatchAPI.Controllers;

[ApiController, Route("api/venues")]
public sealed class VenuesController(SportMatchDbContext db) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> List(CancellationToken ct) =>
        Ok(await db.Venues.AsNoTracking().Where(v => v.Active && v.HasPublished && !v.AdminSuspended && db.Users.Any(u => u.Id == v.OwnerId && u.Active)).Select(v => new
        {
            v.Id,
            v.Name,
            v.Address,
            v.Sport,
            v.Phone,
            v.OpenHour,
            v.CloseHour,
            v.Active,
            v.CoverFileId,
            rating = db.Set<EngagementReview>().Where(r => r.VenueId == v.Id && !r.Hidden && db.Users.Any(u => u.Id == r.AuthorId && u.Active)).Select(r => (double?)r.Stars).Average(),
            reviewCount = db.Set<EngagementReview>().Count(r => r.VenueId == v.Id && !r.Hidden && db.Users.Any(u => u.Id == r.AuthorId && u.Active)),
            photoIds = db.MediaFiles.Where(m => m.VenueId == v.Id && m.Kind == "venue_photo" && m.DeletedAt == null).OrderBy(m => m.CreatedAt).Select(m => m.Id).ToArray(),
            cancellationPolicy = new { thresholdHours = v.CancelThresholdHours, minimumHours = v.CancelMinimumHours, earlyPercent = v.CancelEarlyPercent, latePercent = v.CancelLatePercent },
            courtCount = db.Courts.Count(c => c.VenueId == v.Id && c.Active),
            pricePerHour = db.Courts.Where(c => c.VenueId == v.Id && c.Active).Select(c => (int?)c.PricePerHour).Min(),
        }).OrderBy(v => v.Id).ToListAsync(ct));

    [HttpGet("{venueId}/availability")]
    public async Task<IActionResult> Availability(string venueId, [FromQuery] DateOnly date, CancellationToken ct)
    {
        var today = DateOnly.FromDateTime(DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime);
        if (date < today || date > today.AddDays(30))
            return BadRequest(new { message = "Chọn ngày trong 30 ngày tới." });
        var venue = await db.Venues.AsNoTracking().SingleOrDefaultAsync(v => v.Id == venueId, ct);
        if (venue is null) return NotFound();
        var published = venue.Active && venue.HasPublished && !venue.AdminSuspended && await db.Users.AnyAsync(u => u.Id == venue.OwnerId && u.Active, ct);
        if (!published && User.FindFirst(System.Security.Claims.ClaimTypes.NameIdentifier)?.Value != venue.OwnerId.ToString()) return NotFound();
        var courts = await db.Courts.AsNoTracking().Where(c => c.VenueId == venueId).OrderBy(c => c.Id).ToListAsync(ct);
        var ids = courts.Select(c => c.Id).ToArray();
        var occupied = await db.BookingSlots.AsNoTracking().Where(s => ids.Contains(s.CourtId) && s.Date == date).ToListAsync(ct);
        var blocks = await db.CourtBlocks.AsNoTracking().Where(s => ids.Contains(s.CourtId) && s.Date == date).ToListAsync(ct);
        var bands = await db.PriceBands.AsNoTracking().Where(b => ids.Contains(b.CourtId)).ToListAsync(ct);
        var now = DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime;
        return Ok(new
        {
            date,
            venueId = venue.Id,
            venueName = venue.Name,
            venueAddress = venue.Address,
            venue.Sport,
            venue.Active,
            venue.OpenHour,
            venue.CloseHour,
            courts = courts.Select(c => new
            {
                c.Id,
                c.Name,
                c.PricePerHour,
                c.Active,
                slots = Enumerable.Range(venue.OpenHour, venue.CloseHour - venue.OpenHour).Select(hour => new
                {
                    hour,
                    price = VenueWrites.Rate(c, bands, date, hour),
                    available = published && c.Active && date.ToDateTime(new TimeOnly(hour, 0)) > now &&
                        !occupied.Any(s => s.CourtId == c.Id && s.Hour == hour) &&
                        !blocks.Any(b => b.CourtId == c.Id && b.StartHour <= hour && hour < b.StartHour + b.Hours),
                }),
            }),
        });
    }
}

