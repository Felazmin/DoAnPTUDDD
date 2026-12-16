using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed class UploadMediaRequest
{
    public Guid RequestId { get; set; }
    [Required, StringLength(64)] public string Revision { get; set; } = "";
    [Required] public IFormFile File { get; set; } = null!;
}
public sealed record MediaRevision([Required, StringLength(64)] string Revision);
[ApiController, Route("api"), Authorize]
public sealed class MediaController(SportMatchDbContext db, IMediaStore storage) : ControllerBase
{
    Guid Actor => Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    static string Rev(byte[] bytes) => Convert.ToBase64String(bytes);
    static object Info(MediaFile f) => new { f.Id, f.Kind, fileName = f.FileName, contentType = f.ContentType, size = f.Bytes, f.CreatedAt, revision = Rev(f.Revision) };
    bool Current(ApiUser u) => u.Active && u.SecurityVersion == int.Parse(User.FindFirstValue("auth_version") ?? "0");
    async Task FileLock(Guid id, CancellationToken ct) => await db.Database.ExecuteSqlInterpolatedAsync($"DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource={"SportMatch:media:" + id}, @LockMode='Exclusive', @LockOwner='Transaction', @LockTimeout=10000; IF @r<0 THROW 51004,'File busy. Retry.',1;", ct);
    IActionResult Changed() => Conflict(new { message = "Ảnh hoặc hồ sơ đã thay đổi. Tải lại trước khi thao tác." });
    [HttpGet("media/avatar")]
    public async Task<IActionResult> Avatar(CancellationToken ct) { var u = await db.Users.AsNoTracking().SingleAsync(u => u.Id == Actor, ct); var f = await db.MediaFiles.AsNoTracking().SingleOrDefaultAsync(f => f.Id == u.AvatarFileId && f.DeletedAt == null, ct); return Ok(new { targetRevision = Rev(u.Revision), avatar = f is null ? null : Info(f) }); }
    [HttpGet("owner/venues/{venueId}/media"), Authorize(Roles = "owner")]
    public async Task<IActionResult> List(string venueId, CancellationToken ct)
    {
        var v = await db.Venues.AsNoTracking().SingleOrDefaultAsync(v => v.Id == venueId && v.OwnerId == Actor, ct); if (v is null) return NotFound();
        var files = await db.MediaFiles.AsNoTracking().Where(f => f.VenueId == venueId && f.DeletedAt == null).OrderBy(f => f.CreatedAt).ThenBy(f => f.Id).ToListAsync(ct);
        return Ok(new { targetRevision = Rev(v.Revision), coverId = v.CoverFileId, photos = files.Where(f => f.Kind == "venue_photo").Select(Info), documents = files.Where(f => f.Kind == "legal_document").Select(Info) });
    }
    [HttpPost("media/avatar"), EnableRateLimiting("upload"), RequestSizeLimit(11534336), RequestFormLimits(MultipartBodyLengthLimit = 11534336)]
    public Task<IActionResult> UploadAvatar([FromForm] UploadMediaRequest input, CancellationToken ct) => Upload(null, "avatar", input, ct);
    [HttpPost("owner/venues/{venueId}/media/{kind}"), Authorize(Roles = "owner"), EnableRateLimiting("upload"), RequestSizeLimit(11534336), RequestFormLimits(MultipartBodyLengthLimit = 11534336)]
    public Task<IActionResult> UploadVenue(string venueId, string kind, [FromForm] UploadMediaRequest input, CancellationToken ct) => kind switch { "photo" => Upload(venueId, "venue_photo", input, ct), "document" => Upload(venueId, "legal_document", input, ct), _ => Task.FromResult<IActionResult>(BadRequest()) };
    async Task<IActionResult> Upload(string? venueId, string kind, UploadMediaRequest input, CancellationToken ct)
    {
        if (Request.Form.Files.Count != 1 || input.RequestId == Guid.Empty || input.File.Length <= 0 || input.File.Length > (kind == "legal_document" ? MediaValidation.DocumentLimit : MediaValidation.ImageLimit)) return BadRequest(new { message = "Ảnh tối đa 5 MB; giấy tờ PDF tối đa 10 MB." });
        byte[] bytes; string mime, name;
        try { await using var source = input.File.OpenReadStream(); using var output = new MemoryStream(); var buffer = new byte[65536]; int n; while ((n = await source.ReadAsync(buffer, ct)) > 0) { if (output.Length + n > MediaValidation.DocumentLimit) return BadRequest(); output.Write(buffer, 0, n); } bytes = output.ToArray(); (mime, name) = MediaValidation.Check(bytes, input.File.FileName, kind); }
        catch (InvalidDataException e) { return BadRequest(new { message = e.Message }); }
        var hash = MediaValidation.Hash(bytes); await using var tx = await db.Database.BeginTransactionAsync(ct);
        if (venueId is null) await StaffAccess.LockAsync(db, Actor, ct); else await VenueWrites.LockAsync(db, venueId, ct);
        await FileLock(input.RequestId, ct);
        var u = await db.Users.SingleAsync(u => u.Id == Actor, ct); if (!Current(u)) return Unauthorized();
        var v = venueId is null ? null : await db.Venues.SingleOrDefaultAsync(v => v.Id == venueId && v.OwnerId == Actor, ct); if (venueId is not null && v is null) return NotFound();
        var old = await db.MediaFiles.SingleOrDefaultAsync(f => f.Id == input.RequestId, ct);
        if (old is not null) { if (old.OwnerId != Actor) return NotFound(); return old.DeletedAt == null && old.Kind == kind && old.VenueId == venueId && old.Hash == hash && old.FileName == name ? Ok(new { file = Info(old), targetRevision = Rev(v?.Revision ?? u.Revision) }) : Changed(); }
        if (await db.Set<ChatFile>().AnyAsync(f=>f.Id==input.RequestId,ct) || await db.SocialProofs.AnyAsync(f=>f.Id==input.RequestId,ct) || await db.TournamentProofs.AnyAsync(f=>f.Id==input.RequestId,ct)) return Changed();
        if (v?.ReviewState == "pending") return Conflict(new { message = "Rút hồ sơ trước khi thay ảnh hoặc giấy tờ." });
        if (input.Revision != Rev(v?.Revision ?? u.Revision)) return Changed();
        var count = await db.MediaFiles.CountAsync(f => f.VenueId == venueId && f.OwnerId == Actor && f.Kind == kind && f.DeletedAt == null, ct);
        if (venueId is not null && count >= (kind == "venue_photo" ? 10 : 5)) return BadRequest(new { message = kind == "venue_photo" ? "Mỗi cơ sở tối đa 10 ảnh. Xóa ảnh cũ trước khi thêm." : "Mỗi cơ sở tối đa 5 giấy tờ. Xóa tệp cũ trước khi thêm." });
        Guid? obsolete = null;
        if (venueId is null) { obsolete = u.AvatarFileId; if (obsolete is not null) { var previous = await db.MediaFiles.SingleAsync(f => f.Id == obsolete, ct); previous.DeletedAt = DateTimeOffset.UtcNow; await db.SaveChangesAsync(ct); } u.AvatarFileId = input.RequestId; }
        else { if (kind == "venue_photo" && v!.CoverFileId is null) v.CoverFileId = input.RequestId; db.Entry(v!).Property(x => x.Name).IsModified = true; }
        var file = new MediaFile { Id = input.RequestId, OwnerId = Actor, VenueId = venueId, Kind = kind, FileName = name, ContentType = mime, Hash = hash, Bytes = bytes.Length, CreatedAt = DateTimeOffset.UtcNow }; db.MediaFiles.Add(file);
        try {
            await using(var existing=storage.Open(file.Id)) {
                if(existing is not null) {using var memory=new MemoryStream();await existing.CopyToAsync(memory,ct);if(MediaValidation.Hash(memory.ToArray())!=hash)return Changed();}
                else await storage.SaveNew(file.Id,bytes,ct);
            }
            await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);
        } catch(IOException) {return StatusCode(503,new {message="Giữ nguyên tệp và mã yêu cầu để thử lại."});}
        if (obsolete is Guid oldId && !await db.SubmissionFiles.AnyAsync(x=>x.FileId==oldId,ct) && !await db.Set<ChatFile>().AnyAsync(x=>x.Id==oldId,ct) && !await db.SocialProofs.AnyAsync(x=>x.Id==oldId,ct) && !await db.TournamentProofs.AnyAsync(x=>x.Id==oldId,ct)) storage.Delete(oldId);        return Ok(new { file = Info(file), targetRevision = Rev(v?.Revision ?? u.Revision) });
    }
    [HttpPost("owner/venues/{venueId}/media/{id:guid}/cover"), Authorize(Roles = "owner")]
    public async Task<IActionResult> Cover(string venueId, Guid id, MediaRevision input, CancellationToken ct)
    {
        await using var tx = await db.Database.BeginTransactionAsync(ct); await VenueWrites.LockAsync(db, venueId, ct);
        var v = await db.Venues.SingleOrDefaultAsync(v => v.Id == venueId && v.OwnerId == Actor, ct); if (v is null) return NotFound();
        if (v.ReviewState == "pending") return Conflict(new { message = "Rút hồ sơ trước khi đổi ảnh bìa." });
        if (!await db.MediaFiles.AnyAsync(f => f.Id == id && f.VenueId == venueId && f.Kind == "venue_photo" && f.DeletedAt == null, ct)) return NotFound();
        if (v.CoverFileId == id) return Ok(new { targetRevision = Rev(v.Revision) });
        if (input.Revision != Rev(v.Revision)) return Changed(); v.CoverFileId = id; await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(new { targetRevision = Rev(v.Revision) });
    }
    [HttpDelete("media/{id:guid}")]
    public async Task<IActionResult> Delete(Guid id, [FromQuery] string revision, [FromQuery] string targetRevision, CancellationToken ct)
    {
        var hint = await db.MediaFiles.AsNoTracking().SingleOrDefaultAsync(f => f.Id == id && f.OwnerId == Actor, ct); if (hint is null) return NotFound();
        await using var tx = await db.Database.BeginTransactionAsync(ct); if (hint.VenueId is null) await StaffAccess.LockAsync(db, Actor, ct); else await VenueWrites.LockAsync(db, hint.VenueId, ct); await FileLock(id, ct);
        var u = await db.Users.SingleAsync(u => u.Id == Actor, ct); if (!Current(u)) return Unauthorized();
        var file = await db.MediaFiles.SingleAsync(f => f.Id == id, ct); if (file.DeletedAt is not null) return Ok(new { deleted = true });
        var v = hint.VenueId is null ? null : await db.Venues.SingleOrDefaultAsync(v => v.Id == hint.VenueId && v.OwnerId == Actor, ct); if (hint.VenueId is not null && v is null) return NotFound();
        if (v?.ReviewState == "pending") return Conflict(new { message = "Rút hồ sơ trước khi xóa tệp." });
        if (revision != Rev(file.Revision) || targetRevision != Rev(v?.Revision ?? u.Revision)) return Changed();
        if (v is null) { if (u.AvatarFileId != id) return Changed(); u.AvatarFileId = null; }
        else { if (v.CoverFileId == id) v.CoverFileId = await db.MediaFiles.Where(f => f.Id != id && f.VenueId == v.Id && f.Kind == "venue_photo" && f.DeletedAt == null).OrderBy(f => f.CreatedAt).Select(f => (Guid?)f.Id).FirstOrDefaultAsync(ct); db.Entry(v).Property(x => x.Name).IsModified = true; }
        file.DeletedAt = DateTimeOffset.UtcNow; await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); if (!await db.SubmissionFiles.AnyAsync(x => x.FileId == id, ct) && !await db.Set<ChatFile>().AnyAsync(x=>x.Id==id,ct) && !await db.SocialProofs.AnyAsync(x=>x.Id==id,ct) && !await db.TournamentProofs.AnyAsync(x=>x.Id==id,ct)) storage.Delete(id); return Ok(new { deleted = true });
    }
    [HttpGet("media/{id:guid}"), AllowAnonymous]
    public async Task<IActionResult> Read(Guid id, CancellationToken ct)
    {
        var f = await db.MediaFiles.AsNoTracking().SingleOrDefaultAsync(f => f.Id == id, ct); if (f is null) return NotFound();
        var evidence = await db.SubmissionFiles.AnyAsync(x => x.FileId == id, ct);
        var admin = User.IsInRole("admin") && evidence;
        var owned = User.Identity?.IsAuthenticated == true && Actor == f.OwnerId;
        if (f.DeletedAt != null && !(evidence && (owned || admin))) return NotFound();
        var active = await db.Users.AnyAsync(u => u.Id == f.OwnerId && u.Active, ct);
        var published = f.Kind == "avatar" ? active : f.Kind == "venue_photo" && active && await db.Venues.AnyAsync(v => v.Id == f.VenueId && v.Active && v.HasPublished && !v.AdminSuspended, ct);
        if (!owned && !published && !admin) return NotFound();
        var stream = storage.Open(id); if (stream is null) return NotFound();
        Response.Headers.CacheControl = "no-store"; Response.Headers.XContentTypeOptions = "nosniff";
        return f.Kind == "legal_document" ? File(stream, f.ContentType, f.FileName, enableRangeProcessing: true) : File(stream, f.ContentType, enableRangeProcessing: true);
    }
}

