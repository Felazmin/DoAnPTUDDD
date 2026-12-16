using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Contracts;
using SportMatchAPI.Data;

namespace SportMatchAPI.Controllers;

[ApiController, Route("api/owner/venues"), Authorize(Roles = "owner")]
public sealed class OwnerVenuesController(SportMatchDbContext db) : ControllerBase
{
    private Guid Actor => Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    private static DateOnly Today => DateOnly.FromDateTime(DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime);
    private static readonly string[] Sports = ["Cầu lông", "Pickleball", "Bóng đá", "Bóng rổ", "Quần vợt", "Bóng bàn", "Bóng đá trong nhà", "Đa năng"];
    private static object CourtView(Court c, IEnumerable<PriceBand> bands) => new
    {
        c.Id,
        c.Name,
        c.PricePerHour,
        c.Active,
        revision = Convert.ToBase64String(c.Revision),
        bands = bands.Where(b => b.CourtId == c.Id).Select(b => new { b.Weekday, b.FromHour, b.ToHour, b.FromDate, b.ToDate, b.Price }),
    };
    private async Task<object> View(Venue v, CancellationToken ct)
    {
        var courts = await db.Courts.AsNoTracking().Where(c => c.VenueId == v.Id).OrderBy(c => c.Id).ToListAsync(ct);
        var ids = courts.Select(c => c.Id).ToArray();
        var bands = await db.PriceBands.AsNoTracking().Where(b => ids.Contains(b.CourtId)).ToListAsync(ct);
        var blocks = await db.CourtBlocks.AsNoTracking().Where(b => ids.Contains(b.CourtId) && b.Date >= Today)
            .OrderBy(b => b.Date).ThenBy(b => b.StartHour).ToListAsync(ct);
        return new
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
            v.HasPublished,
            v.ReviewState,
            v.ReviewNote,
            v.AdminSuspended,
            draft = v.DraftJson is null ? null : System.Text.Json.JsonSerializer.Deserialize<ReviewProfile>(v.DraftJson),
            revision = Convert.ToBase64String(v.Revision),
            cancellationPolicy = new { thresholdHours = v.CancelThresholdHours, minimumHours = v.CancelMinimumHours, earlyPercent = v.CancelEarlyPercent, latePercent = v.CancelLatePercent },
            courts = courts.Select(c => CourtView(c, bands)),
            blocks = blocks.Select(b => new { b.Id, b.CourtId, b.Date, b.StartHour, b.Hours, b.Reason, revision = Convert.ToBase64String(b.Revision) })
        };
    }
    private IActionResult Invalid(string message) => BadRequest(new { message });
    private static bool SameRevision(byte[] actual, string? revision) => Convert.ToBase64String(actual) == revision;
    private string? VenueError(VenueRequest r) => r.Name.Trim().Length < 3 || r.Address.Trim().Length < 5
        ? "Kiểm tra tên và địa chỉ cơ sở." : !Sports.Contains(r.Sport) ? "Môn thể thao không hợp lệ."
        : r.OpenHour >= r.CloseHour ? "Giờ đóng cửa phải sau giờ mở cửa." : null;

    [HttpGet]
    public async Task<IActionResult> List(CancellationToken ct)
    {
        var venues = await db.Venues.AsNoTracking().Where(v => v.OwnerId == Actor).OrderBy(v => v.Id).ToListAsync(ct);
        var result = new List<object>();
        foreach (var v in venues) result.Add(await View(v, ct));
        return Ok(result);
    }

    [HttpPut("{id}/cancellation-policy")]
    public async Task<IActionResult> Policy(string id, CancellationPolicyRequest input, CancellationToken ct)
    {
        if (input.MinimumHours > input.ThresholdHours || input.LatePercent > input.EarlyPercent)
            return Invalid("Thời hạn tối thiểu không được lớn hơn mốc hủy sớm; tỷ lệ hoàn muộn không được cao hơn hoàn sớm.");
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await VenueWrites.LockAsync(db, id, ct);
        var venue = await db.Venues.SingleOrDefaultAsync(v => v.Id == id && v.OwnerId == Actor, ct);
        if (venue is null) return NotFound();
        if (!SameRevision(venue.Revision, input.Revision)) return Conflict(new { message = "Chính sách đã thay đổi. Tải lại trước khi lưu." });
        venue.CancelThresholdHours = input.ThresholdHours; venue.CancelMinimumHours = input.MinimumHours;
        venue.CancelEarlyPercent = input.EarlyPercent; venue.CancelLatePercent = input.LatePercent;
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await View(venue, ct));
    }

    [HttpPost]
    public async Task<IActionResult> Create(VenueRequest input, CancellationToken ct)
    {
        if (VenueError(input) is string error) return Invalid(error);
        if (input.RequestId is null || input.RequestId == Guid.Empty) return Invalid("Thiếu mã yêu cầu tạo cơ sở.");
        var id = "venue-" + input.RequestId.Value.ToString("N");
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await VenueWrites.LockAsync(db, id, ct);
        var existing = await db.Venues.SingleOrDefaultAsync(v => v.Id == id, ct);
        if (existing is not null)
        {
            if (existing.OwnerId != Actor) return NotFound();
            if (existing.Name != input.Name.Trim() || existing.Address != input.Address.Trim() || existing.Phone != input.Phone || existing.Sport != input.Sport || existing.OpenHour != input.OpenHour || existing.CloseHour != input.CloseHour || existing.Active != input.Active)
                return Conflict(new { message = "Mã tạo cơ sở đã được dùng. Cập nhật danh sách trước khi thử lại." });
            return Ok(await View(existing, ct));
        }
        var venue = new Venue { Id = id, OwnerId = Actor, Name = input.Name.Trim(), Address = input.Address.Trim(), Sport = input.Sport, Phone = input.Phone, OpenHour = input.OpenHour, CloseHour = input.CloseHour, Active = input.Active };
        db.Venues.Add(venue); await db.SaveChangesAsync(ct); await tx.CommitAsync(ct);
        return StatusCode(201, await View(venue, ct));
    }

    [HttpPut("{id}")]
    public async Task<IActionResult> Update(string id, VenueRequest input, CancellationToken ct)
    {
        if (VenueError(input) is string error) return Invalid(error);
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await VenueWrites.LockAsync(db, id, ct);
        var v = await db.Venues.SingleOrDefaultAsync(v => v.Id == id && v.OwnerId == Actor, ct);
        if (v is null) return NotFound();
        if (!SameRevision(v.Revision, input.Revision)) return Conflict(new { message = "Hồ sơ đã thay đổi. Tải lại trước khi lưu." });
        var ids = db.Courts.Where(c => c.VenueId == id).Select(c => c.Id);
        if (await db.Bookings.AnyAsync(b => ids.Contains(b.CourtId) && b.CancelledAt == null && b.Date >= Today && (b.StartHour < input.OpenHour || b.StartHour + b.Hours > input.CloseHour), ct) ||
            await db.CourtBlocks.AnyAsync(b => ids.Contains(b.CourtId) && b.Date >= Today && (b.StartHour < input.OpenHour || b.StartHour + b.Hours > input.CloseHour), ct) ||
            await db.PriceBands.AnyAsync(b => ids.Contains(b.CourtId) && b.ToDate >= Today && (b.FromHour < input.OpenHour || b.ToHour > input.CloseHour), ct))
            return Conflict(new { message = "Giờ mới nằm ngoài lịch đặt, giờ khóa hoặc bảng giá hiện có. Hãy xử lý các mục đó trước." });
        if (v.ReviewState == "pending") return Conflict(new { message = "Hồ sơ đang chờ duyệt. Rút hồ sơ trước khi chỉnh sửa." });
        var profile = new ReviewProfile(input.Name.Trim(), input.Address.Trim(), input.Sport, input.Phone, input.OpenHour, input.CloseHour);
        if (v.HasPublished) { v.DraftJson = System.Text.Json.JsonSerializer.Serialize(profile); v.ReviewState = "draft"; }
        else ReviewModels.Apply(v, profile);
        v.Active = input.Active;
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await View(v, ct));
    }

    [HttpPost("{id}/courts")]
    [HttpPut("{id}/courts/{courtId:int}")]
    public async Task<IActionResult> SaveCourt(string id, CourtRequest input, CancellationToken ct, int? courtId = null)
    {
        if (input.Name.Trim().Length < 2 || input.PricePerHour % 1000 != 0) return Invalid("Tên sân cần ít nhất 2 ký tự; giá cần là bội số của 1.000đ.");
        await using var tx = await db.Database.BeginTransactionAsync(ct); await VenueWrites.LockAsync(db, id, ct);
        if (!await db.Venues.AnyAsync(v => v.Id == id && v.OwnerId == Actor, ct)) return NotFound();
        if (await db.Venues.AnyAsync(v => v.Id == id && v.ReviewState == "pending", ct)) return Conflict(new { message = "Rút hồ sơ trước khi sửa sân con." });
        var court = courtId.HasValue ? await db.Courts.SingleOrDefaultAsync(c => c.Id == courtId && c.VenueId == id, ct) : null;
        if (courtId.HasValue && court is null) return NotFound();
        if (court is not null && !SameRevision(court.Revision, input.Revision)) return Conflict(new { message = "Sân con đã thay đổi. Tải lại trước khi lưu." });
        if (await db.Courts.AnyAsync(c => c.VenueId == id && c.Id != (courtId ?? 0) && c.Name == input.Name.Trim(), ct)) return Conflict(new { message = "Tên sân con đã tồn tại trong cơ sở." });
        if (court is null)
        {
            if (await db.Courts.CountAsync(c => c.VenueId == id, ct) >= 20) return Invalid("Mỗi cơ sở tối đa 20 sân con.");
            court = new Court { VenueId = id, Name = input.Name.Trim() }; db.Courts.Add(court);
        }
        court.Name = input.Name.Trim(); court.PricePerHour = input.PricePerHour; court.Active = input.Active;
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct);
        return Ok(await View(await db.Venues.SingleAsync(v => v.Id == id, ct), ct));
    }

    [HttpPut("{id}/courts/{courtId:int}/prices")]
    public async Task<IActionResult> Prices(string id, int courtId, BandsRequest input, CancellationToken ct)
    {
        await using var tx = await db.Database.BeginTransactionAsync(ct); await VenueWrites.LockAsync(db, id, ct);
        var venue = await db.Venues.SingleOrDefaultAsync(v => v.Id == id && v.OwnerId == Actor, ct);
        if (venue is null) return NotFound();
        var court = await db.Courts.SingleOrDefaultAsync(c => c.Id == courtId && c.VenueId == id, ct);
        if (court is null) return NotFound();
        if (!SameRevision(court.Revision, input.Revision)) return Conflict(new { message = "Giá sân đã thay đổi. Tải lại trước khi lưu." });
        var bands = input.Bands;
        if (bands.Any(b => b.FromHour >= b.ToHour || b.FromHour < venue.OpenHour || b.ToHour > venue.CloseHour || b.FromDate > b.ToDate || b.Price % 1000 != 0)) return Invalid("Kiểm tra thời gian, ngày hiệu lực và giá của bảng giá.");
        for (var i = 0; i < bands.Length; i++) for (var j = i + 1; j < bands.Length; j++)
        {
            var a = bands[i]; var b = bands[j];
            if (a.Weekday == b.Weekday && a.FromDate <= b.ToDate && b.FromDate <= a.ToDate && a.FromHour < b.ToHour && b.FromHour < a.ToHour)
                return Invalid("Các dòng bảng giá không được chồng ngày và khung giờ.");
        }
        db.PriceBands.RemoveRange(await db.PriceBands.Where(b => b.CourtId == courtId).ToListAsync(ct));
        db.PriceBands.AddRange(bands.Select(b => new PriceBand { CourtId = courtId, Weekday = b.Weekday, FromHour = b.FromHour, ToHour = b.ToHour, FromDate = b.FromDate, ToDate = b.ToDate, Price = b.Price }));
        db.Entry(court).Property(c => c.Name).IsModified = true; // bumps the shared price revision
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await View(venue, ct));
    }

    [HttpPost("{id}/blocks")]
    public async Task<IActionResult> Block(string id, BlockRequest input, CancellationToken ct)
    {
        if (input.RequestId == Guid.Empty || input.Reason.Trim().Length < 3) return Invalid("Kiểm tra mã yêu cầu và lý do khóa.");
        await using var tx = await db.Database.BeginTransactionAsync(ct); await VenueWrites.LockAsync(db, id, ct);
        var venue = await db.Venues.SingleOrDefaultAsync(v => v.Id == id && v.OwnerId == Actor, ct);
        if (venue is null) return NotFound();
        if (!await db.Courts.AnyAsync(c => c.Id == input.CourtId && c.VenueId == id, ct)) return NotFound();
        var old = await db.CourtBlocks.SingleOrDefaultAsync(b => b.Id == input.RequestId, ct);
        if (old is not null)
        {
            if (old.CourtId != input.CourtId || old.Date != input.Date || old.StartHour != input.StartHour || old.Hours != input.Hours || old.Reason != input.Reason.Trim()) return Conflict(new { message = "Mã yêu cầu khóa đã được dùng cho nội dung khác." });
            return Ok(await View(venue, ct));
        }
        var now = DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime;
        if (input.Date < Today || input.Date > Today.AddDays(30) || input.StartHour < venue.OpenHour || input.StartHour + input.Hours > venue.CloseHour || input.Date.ToDateTime(new TimeOnly(input.StartHour, 0)) <= now)
            return Invalid("Chỉ khóa giờ còn ở tương lai, trong giờ mở cửa và trong 30 ngày tới.");
        if (await db.BookingSlots.AnyAsync(s => s.CourtId == input.CourtId && s.Date == input.Date && s.Hour >= input.StartHour && s.Hour < input.StartHour + input.Hours, ct) ||
            await db.CourtBlocks.AnyAsync(b => b.CourtId == input.CourtId && b.Date == input.Date && b.StartHour < input.StartHour + input.Hours && input.StartHour < b.StartHour + b.Hours, ct))
            return Conflict(new { message = "Khung giờ đã có lịch đặt hoặc bị khóa. Không ghi đè lịch của khách." });
        db.CourtBlocks.Add(new CourtBlock { Id = input.RequestId, CourtId = input.CourtId, Date = input.Date, StartHour = input.StartHour, Hours = input.Hours, Reason = input.Reason.Trim() });
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await View(venue, ct));
    }

    [HttpDelete("{id}/blocks/{blockId:guid}")]
    public async Task<IActionResult> Unblock(string id, Guid blockId, [FromQuery] string revision, CancellationToken ct)
    {
        await using var tx = await db.Database.BeginTransactionAsync(ct); await VenueWrites.LockAsync(db, id, ct);
        var venue = await db.Venues.SingleOrDefaultAsync(v => v.Id == id && v.OwnerId == Actor, ct);
        if (venue is null) return NotFound();
        var block = await db.CourtBlocks.SingleOrDefaultAsync(b => b.Id == blockId && db.Courts.Any(c => c.Id == b.CourtId && c.VenueId == id), ct);
        if (block is null) return NotFound();
        if (!SameRevision(block.Revision, revision)) return Conflict(new { message = "Giờ khóa đã thay đổi. Tải lại trước khi mở khóa." });
        if(await db.TournamentCourts.AnyAsync(x=>x.BlockId==blockId,ct)) return Conflict(new {message="Khung giờ thuộc giải đấu. Hủy hoặc sửa giải đấu để thay đổi lịch."});
        if(await db.SocialCourts.AnyAsync(x=>x.BlockId==blockId,ct)) return Conflict(new {message="Khung giờ thuộc sự kiện social. Hủy hoặc sửa sự kiện để thay đổi lịch."});
        db.CourtBlocks.Remove(block); await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await View(venue, ct));
    }
}
