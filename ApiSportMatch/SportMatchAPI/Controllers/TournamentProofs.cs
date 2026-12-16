using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed partial class TournamentController
{
    [HttpPost("orders/{id:guid}/proof"), Authorize(Roles = "customer"), EnableRateLimiting("upload"), RequestSizeLimit(500000), RequestFormLimits(MultipartBodyLengthLimit = 500000)]
    public async Task<IActionResult> UploadProof(Guid id, [FromForm] UploadMediaRequest r, CancellationToken ct)
    {
        if (r.RequestId == Guid.Empty || Request.Form.Files.Count != 1 || r.File.Length < 1 || r.File.Length > 400000) return BadRequest(new { message = "Chứng từ là ảnh JPG/PNG tối đa 400.000 byte." });
        byte[] bytes; string mime, name; try { await using var input = r.File.OpenReadStream(); using var output = new MemoryStream(); await input.CopyToAsync(output, ct); bytes = output.ToArray(); if (bytes.Length > 400000) return BadRequest(); (mime, name) = MediaValidation.Check(bytes, r.File.FileName, "avatar"); } catch (InvalidDataException ex) { return BadRequest(new { message = ex.Message }); }
        var hint = await Visible().AsNoTracking().SingleOrDefaultAsync(o => o.Id == id, ct); if (hint is null) return NotFound(); var e = await db.TournamentEvents.AsNoTracking().SingleAsync(e => e.Id == hint.EventId, ct);
        await using var tx = await db.Database.BeginTransactionAsync(ct); await Lock(e, ct); await TournamentRules.Expire(db, e.Id, ct);
        await db.Database.ExecuteSqlInterpolatedAsync($"DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource={"SportMatch:media:" + r.RequestId},@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000; IF @r<0 THROW 51004,'File busy.',1;", ct);
        var o = await Visible().SingleAsync(o => o.Id == id, ct); var hash = MediaValidation.Hash(bytes); var old = await db.TournamentProofs.SingleOrDefaultAsync(f => f.Id == r.RequestId, ct);
        if (old is not null) return old.OrderId == id && old.Hash == hash && old.FileName == name ? Ok(new { proofId = old.Id, order = await OrderView(o, ct) }) : Changed();
        if (TournamentRules.Rev(o.Revision) != r.Revision) return Changed(); if (o.CancelledAt != null || DateTimeOffset.UtcNow >= o.Deadline || o.CancellationState == "requested" || !(o.PaymentState == "awaiting_proof" || o.PaymentState == "rejected")) return Changed("Vé đã hết hạn hoặc không nhận ảnh chứng từ ở trạng thái này.");
        if (await db.TournamentProofs.CountAsync(f => f.OrderId == id, ct) >= 10) return BadRequest(new { message = "Mỗi đơn tối đa 10 lần tải chứng từ. Liên hệ ban tổ chức để xử lý." });
        var file = new TournamentProof { Id = r.RequestId, OrderId = id, FileName = name, ContentType = mime, Size = bytes.Length, Hash = hash, CreatedAt = DateTimeOffset.UtcNow }; db.TournamentProofs.Add(file); o.DraftProofId = file.Id;
        // Do not delete a file after an uncertain SQL commit. A retry may recover an identical unreferenced file.
        if (await db.Set<ChatFile>().AnyAsync(m=>m.Id==file.Id,ct) || await db.MediaFiles.AnyAsync(m => m.Id == file.Id, ct) || await db.SocialProofs.AnyAsync(m=>m.Id==file.Id,ct)) return Changed("Mã tệp đã được dùng.");
        try
        {
            await using (var existing = storage.Open(file.Id))
            {
                if (existing is not null) { if (existing.Length != bytes.Length) return Changed("Mã tệp đã được dùng cho ảnh khác."); using var memory = new MemoryStream(); await existing.CopyToAsync(memory, ct); if (MediaValidation.Hash(memory.ToArray()) != hash) return Changed("Mã tệp đã được dùng cho ảnh khác."); }
                else await storage.SaveNew(file.Id, bytes, ct);
            }
            await db.SaveChangesAsync(ct); await tx.CommitAsync(ct);
        }
        catch (IOException) { return StatusCode(503, new { message = "Chưa hoàn tất lưu chứng từ. Giữ nguyên ảnh và mã yêu cầu để thử lại." }); }
        return Ok(new { proofId = file.Id, order = await OrderView(o, ct) });
    }
    [HttpGet("proofs/{id:guid}"), Authorize(Roles = "customer,owner,employee")]
    public async Task<IActionResult> ReadProof(Guid id, CancellationToken ct) { var f = await db.TournamentProofs.AsNoTracking().SingleOrDefaultAsync(f => f.Id == id, ct); if (f is null) return NotFound(); var o = await Visible().AsNoTracking().SingleOrDefaultAsync(o => o.Id == f.OrderId, ct); if (o is null) return NotFound(); var venue = await db.TournamentEvents.Where(e => e.Id == o.EventId).Select(e => e.VenueId).SingleAsync(ct); if (!Customer && (f.SubmittedAt == null || !await Can(venue, "onsite", ct))) return NotFound(); var stream = storage.Open(id); if (stream is null) return NotFound(); Response.Headers.CacheControl = "no-store"; Response.Headers.XContentTypeOptions = "nosniff"; return File(stream, f.ContentType, enableRangeProcessing: true); }
}

