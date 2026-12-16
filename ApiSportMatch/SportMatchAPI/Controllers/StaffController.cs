using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Contracts;
using SportMatchAPI.Data;

namespace SportMatchAPI.Controllers;

[ApiController, Route("api/owner/employees"), Authorize(Roles = "owner")]
public sealed class StaffController(SportMatchDbContext db, IPasswordHasher<ApiUser> hasher) : ControllerBase
{
    Guid Actor => Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    async Task<object> View(StaffProfile s, CancellationToken ct)
    {
        var u = await db.Users.AsNoTracking().SingleAsync(x => x.Id == s.UserId, ct);
        return new
        {
            id = u.Id,
            name = u.DisplayName,
            phone = u.Phone,
            s.Position,
            u.Active,
            permissions = StaffAccess.Granted(s),
            venueIds = await db.StaffVenues.Where(x => x.UserId == u.Id).Select(x => x.VenueId).ToArrayAsync(ct),
            revision = Convert.ToBase64String(s.Revision)
        };
    }
    [HttpGet]
    public async Task<IActionResult> List(CancellationToken ct)
    {
        var result = new List<object>();
        foreach (var s in await db.StaffProfiles.AsNoTracking().Where(s => s.OwnerId == Actor).OrderBy(s => s.UserId).ToListAsync(ct)) result.Add(await View(s, ct));
        return Ok(result);
    }
    [HttpPost] public Task<IActionResult> Create(StaffRequest input, CancellationToken ct) => Save(input.RequestId, input, true, ct);
    [HttpPut("{id:guid}")] public Task<IActionResult> Update(Guid id, StaffRequest input, CancellationToken ct) => Save(id, input, false, ct);
    async Task<IActionResult> Save(Guid id, StaffRequest input, bool create, CancellationToken ct)
    {
        if (id == Guid.Empty || input.Name.Trim().Length < 2 || input.Position.Trim().Length < 2 ||
            input.Permissions.Except(StaffAccess.Permissions).Any() || input.Permissions.Distinct().Count() != input.Permissions.Length ||
            input.Permissions.Length > 0 && !input.Permissions.Contains("schedule") || create && string.IsNullOrEmpty(input.Password))
            return BadRequest(new { message = "Kiểm tra họ tên, chức vụ, mật khẩu và quyền xem lịch bắt buộc khi cấp quyền khác." });
        var venues = input.VenueIds.Distinct().ToArray();
        if (venues.Length != input.VenueIds.Length || await db.Venues.CountAsync(v => venues.Contains(v.Id) && v.OwnerId == Actor, ct) != venues.Length)
            return BadRequest(new { message = "Chỉ được phân công cơ sở thuộc chủ sân hiện tại." });
        await using var tx = await db.Database.BeginTransactionAsync(ct); await StaffAccess.LockAsync(db, id, ct);
        var s = await db.StaffProfiles.SingleOrDefaultAsync(s => s.UserId == id && s.OwnerId == Actor, ct);
        if (create && s is not null)
        {
            var old = await db.Users.AsNoTracking().SingleAsync(u => u.Id == id, ct);
            var scope = await db.StaffVenues.Where(v => v.UserId == id).Select(v => v.VenueId).ToArrayAsync(ct);
            return old.DisplayName == input.Name.Trim() && old.Phone == input.Phone && s.Position == input.Position.Trim() && old.Active == input.Active &&
                StaffAccess.Granted(s).Order().SequenceEqual(input.Permissions.Order()) && scope.Order().SequenceEqual(venues.Order()) &&
                hasher.VerifyHashedPassword(old, old.PasswordHash, input.Password!) != PasswordVerificationResult.Failed
                ? Ok(await View(s, ct)) : Conflict(new { message = "Mã yêu cầu đã được dùng cho nội dung khác." });
        }
        if (!create && s is null) return NotFound();
        if (create && await db.Users.AnyAsync(u => u.Id == id, ct)) return Conflict(new { message = "Mã tài khoản đã tồn tại." });
        if (await db.Users.AnyAsync(u => u.Id != id && (u.Phone == input.Phone || u.Identifier == input.Phone), ct))
            return Conflict(new { message = "Số điện thoại đã được sử dụng." });
        ApiUser u;
        if (create)
        {
            u = new ApiUser { Id = id, Identifier = input.Phone, Phone = input.Phone, DisplayName = input.Name.Trim(), Role = "employee", PasswordHash = "" }; db.Users.Add(u);
            s = new StaffProfile { UserId = id, OwnerId = Actor }; db.StaffProfiles.Add(s);
        }
        else { u = await db.Users.SingleAsync(u => u.Id == id, ct); if (input.Revision != Convert.ToBase64String(s!.Revision)) return Conflict(new { message = "Hồ sơ đã thay đổi. Tải lại trước khi sửa." }); }
        var oldScopes = await db.StaffVenues.Where(v => v.UserId == id).ToListAsync(ct);
        var removed = oldScopes.Select(v => v.VenueId).Except(venues).ToArray();
        if (await db.StaffShifts.AnyAsync(x => x.UserId == id && !x.Cancelled && (x.Start.AddHours(x.Hours) > DateTimeOffset.UtcNow || x.CheckedInAt != null && x.CheckedOutAt == null) && removed.Contains(x.VenueId), ct))
            return Conflict(new { message = "Còn ca tương lai, ca đang diễn ra hoặc ca chưa chấm công ra. Hủy ca tương lai hoặc hoàn tất ca trước khi gỡ cơ sở." });
        if (!create && (!input.Active && u.Active || !string.IsNullOrEmpty(input.Password))) u.SecurityVersion++;
        u.Identifier = input.Phone; u.Phone = input.Phone; u.DisplayName = input.Name.Trim(); u.Active = input.Active;
        if (!string.IsNullOrEmpty(input.Password)) u.PasswordHash = hasher.HashPassword(u, input.Password);
        s!.Position = input.Position.Trim(); s.Schedule = input.Permissions.Contains("schedule"); s.Attendance = input.Permissions.Contains("attendance");
        s.Onsite = input.Permissions.Contains("onsite"); s.Refund = input.Permissions.Contains("refund"); s.Reports = input.Permissions.Contains("reports");
        if (!create) db.Entry(s).Property(x => x.Position).IsModified = true;
        db.StaffVenues.RemoveRange(oldScopes.Where(v => !venues.Contains(v.VenueId)));
        foreach (var v in venues.Except(oldScopes.Select(v => v.VenueId))) db.StaffVenues.Add(new StaffVenue { UserId = id, VenueId = v });
        try { await db.SaveChangesAsync(ct); }
        catch (DbUpdateConcurrencyException) { return Conflict(new { message = "Hồ sơ đã được sửa trên thiết bị khác." }); }
        catch (DbUpdateException ex) when (ex.InnerException is SqlException { Number: 2601 or 2627 }) { return Conflict(new { message = "Tài khoản hoặc số điện thoại vừa được tạo trên thiết bị khác." }); }
        await tx.CommitAsync(ct); return Ok(await View(s, ct));
    }
}

[ApiController, Route("api/staff/shifts"), Authorize(Roles = "owner,employee")]
public sealed class StaffShiftsController(SportMatchDbContext db) : ControllerBase
{
    Guid Actor => Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    bool Owner => User.IsInRole("owner");
    IQueryable<StaffShift> Visible() => db.StaffShifts.Where(x => Owner ? db.StaffProfiles.Any(s => s.UserId == x.UserId && s.OwnerId == Actor) :
        x.UserId == Actor && StaffAccess.Venues(db, Actor, "schedule").Contains(x.VenueId));
    static object View(StaffShift s, string venueName = "", bool employee = false) => ShiftWork.View(s, venueName, employee);
    [HttpGet]
    public async Task<IActionResult> List([FromQuery] DateOnly? from, [FromQuery] DateOnly? to, CancellationToken ct)
    {
        var first = from ?? DateOnly.FromDateTime(DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime).AddDays(-31);
        if (first.Year < 2000 || first.Year > 2100) return BadRequest(new { message = "Năm báo cáo lịch phải từ 2000 đến 2100." });
        var last = to ?? first.AddDays(121); if (last.Year > 2100 || last < first || last.DayNumber - first.DayNumber > 366) return BadRequest();
        var start = new DateTimeOffset(first.ToDateTime(TimeOnly.MinValue), TimeSpan.FromHours(7)); var end = new DateTimeOffset(last.AddDays(1).ToDateTime(TimeOnly.MinValue), TimeSpan.FromHours(7));
        var rows = await Visible().AsNoTracking().Where(s => s.Start >= start && s.Start < end).OrderBy(s => s.Start).Take(1001).ToArrayAsync(ct);
        if (rows.Length > 1000) return BadRequest(new { message = "Chọn khoảng ngày ngắn hơn." }); var names = await db.Venues.Where(v => rows.Select(s => s.VenueId).Contains(v.Id)).ToDictionaryAsync(v => v.Id, v => v.Name, ct); return Ok(rows.Select(s => View(s, names.GetValueOrDefault(s.VenueId, ""), !Owner)));
    }
    [HttpPost, Authorize(Roles = "owner")]
    public async Task<IActionResult> Create(ShiftRequest input, CancellationToken ct)
    {
        if (input.RequestId == Guid.Empty) return BadRequest();
        await using var tx = await db.Database.BeginTransactionAsync(ct); await StaffAccess.LockAsync(db, input.UserId, ct);
        if (!await db.StaffProfiles.AnyAsync(s => s.UserId == input.UserId && s.OwnerId == Actor, ct)) return NotFound();
        var old = await db.StaffShifts.SingleOrDefaultAsync(s => s.Id == input.RequestId, ct);
        if (old is not null) return old.UserId == input.UserId && old.VenueId == input.VenueId && old.Start == input.Start && old.Hours == input.Hours && old.Note == input.Note.Trim() ? Ok(View(old)) : Conflict();
        var v = await db.Venues.AsNoTracking().SingleOrDefaultAsync(v => v.Id == input.VenueId && v.OwnerId == Actor && v.Active, ct);
        if (input.Start <= DateTimeOffset.UtcNow || input.Start > DateTimeOffset.UtcNow.AddDays(90)) return BadRequest(new { message = "Chỉ phân ca tương lai tối đa 90 ngày." });
        var local = input.Start.ToOffset(TimeSpan.FromHours(7)); var finish = input.Start.AddHours(input.Hours);
        if (v is null || !await StaffAccess.Venues(db, input.UserId, "schedule").ContainsAsync(input.VenueId, ct) || input.Start <= DateTimeOffset.UtcNow || input.Start > DateTimeOffset.UtcNow.AddDays(90) || local.Minute != 0 || local.Second != 0 || local.Millisecond != 0 || local.Hour < v.OpenHour || local.Hour + input.Hours > v.CloseHour)
            return BadRequest(new { message = "Ca phải thuộc cơ sở được giao, trong giờ mở cửa, bắt đầu vào giờ tròn trong 90 ngày tới." });
        if (await db.StaffShifts.AnyAsync(s => s.UserId == input.UserId && !s.Cancelled && s.Start < finish && s.Start.AddHours(s.Hours) > input.Start, ct))
            return Conflict(new { message = "Nhân viên đã có ca trùng giờ." });
        var shift = new StaffShift { Id = input.RequestId, UserId = input.UserId, VenueId = v.Id, Start = input.Start, Hours = input.Hours, Note = input.Note.Trim() };
        db.StaffShifts.Add(shift); await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(View(shift));
    }
    [HttpDelete("{id:guid}"), Authorize(Roles = "owner")]
    public async Task<IActionResult> Cancel(Guid id, [FromQuery] string revision, CancellationToken ct)
    {
        var user = await Visible().Where(s => s.Id == id).Select(s => (Guid?)s.UserId).SingleOrDefaultAsync(ct); if (user is null) return NotFound();
        await using var tx = await db.Database.BeginTransactionAsync(ct); await StaffAccess.LockAsync(db, user.Value, ct);
        var s = await Visible().SingleAsync(s => s.Id == id, ct); if (s.Cancelled) return Ok(View(s));
        if (s.CheckedInAt != null || s.Start <= DateTimeOffset.UtcNow || revision != Convert.ToBase64String(s.Revision)) return Conflict(new { message = "Chỉ hủy ca tương lai chưa chấm công và chưa thay đổi." });
        s.Cancelled = true;
        foreach (var request in await db.ShiftChanges.Where(r => r.ShiftId == id && r.State == "pending").ToListAsync(ct)) { request.State = "withdrawn"; request.ReviewedAt = DateTimeOffset.UtcNow; request.ReviewedBy = Actor; request.ReviewNote = "Ca gốc đã bị chủ sân hủy."; }
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(View(s));
    }
}
